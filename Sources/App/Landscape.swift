import SwiftUI
import NetworkExtension

/// A decorative route, drawn locally. No map tiles, location data or network requests.
struct Landscape: View {
    var status: NEVPNStatus?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let moving = !reduceMotion && (status == .connecting || status == .reasserting)
        TimelineView(.animation(minimumInterval: 1 / 24, paused: !moving)) { timeline in
            Canvas { context, size in
                guard size.width > 0, size.height > 0 else { return }
                let phase = moving ? timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2) / 2 : 0
                let scene = Panorama(size: size, night: scheme == .dark)
                scene.draw(in: &context, status: status, phase: phase)
            }
        }
        .clipped()
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

private struct Panorama {
    let size: CGSize
    let night: Bool

    // Wide, normalized coordinates keep the two waypoints on their ridges as the window resizes.
    func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: x / 800 * size.width, y: y / 240 * size.height)
    }

    func color(_ day: UInt32, _ dark: UInt32) -> Color {
        let hex = night ? dark : day
        return Color(red: Double(hex >> 16) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255)
    }

    func draw(in context: inout GraphicsContext, status: NEVPNStatus?, phase: Double) {
        let scale = min(size.width / 800, size.height / 240)
        let bounds = Path(CGRect(origin: .zero, size: size))
        func gradient(_ colors: [Color], _ start: CGFloat, _ end: CGFloat) -> GraphicsContext.Shading {
            .linearGradient(Gradient(colors: colors), startPoint: point(400, start), endPoint: point(400, end))
        }
        func circle(_ center: CGPoint, _ radius: CGFloat) -> Path {
            let r = radius * scale
            return Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: 2*r, height: 2*r))
        }
        func polygon(_ points: [(CGFloat, CGFloat)]) -> Path {
            Path { p in
                p.addLines(points.map { point($0.0, $0.1) })
                p.closeSubpath()
            }
        }

        // Sky, low sun, and luminous bands of haze.
        context.fill(bounds, with: gradient([color(0x6985F5, 0x141E50), color(0xB49DF2, 0x3B397E),
                                              color(0xFFB79C, 0xB26396), color(0xFFDF9F, 0xE89187)], 0, 157))
        let sun = point(517, 94)
        context.fill(bounds, with: .radialGradient(Gradient(colors: [.orange.opacity(0.35), .clear]),
                                                   center: sun, startRadius: 0, endRadius: 185 * scale))
        for radius in [83, 61, 46] {
            context.fill(circle(sun, CGFloat(radius)), with: .color(.white.opacity(0.09)))
        }
        context.fill(circle(sun, 37), with: gradient([.white, color(0xFFEAB3, 0xF5CFFF)], 56, 128))
        if night {
            for i in 1...58 {
                context.fill(circle(point(CGFloat(i*173 % 800), CGFloat(i*i*7 % 95)), i % 4 == 0 ? 1.3 : 0.7),
                             with: .color(.white.opacity(0.73)))
            }
        }
        for (x,y,w) in [(12,64,118), (90,72,82), (345,95,98), (554,83,115), (634,74,55), (703,37,93)] {
            let cloud = Path(ellipseIn: CGRect(origin: point(CGFloat(x), CGFloat(y)),
                                               size: CGSize(width: CGFloat(w)*scale, height: 4*scale)))
            context.fill(cloud, with: .color(.white.opacity(night ? 0.09 : 0.27)))
        }

        let horizon = polygon([(0,108),(88,72),(124,95),(173,76),(236,121),(294,89),(333,115),
                               (368,103),(404,129),(459,110),(499,134),(554,106),(594,120),
                               (703,54),(758,92),(800,68),(800,176),(0,176)])
        context.fill(horizon, with: gradient([color(0x997FCF,0x51498E),color(0xF5B0AA,0xCA789F)], 61, 155))
        let peaks = polygon([(0,73),(59,102),(115,114),(206,53),(232,79),(244,78),(324,137),
                             (347,129),(385,145),(454,167),(0,178)])
        context.fill(peaks, with: gradient([color(0x5D62C0,0x333C83),color(0xBA8EC5,0x7867AC)], 55, 166))
        context.fill(polygon([(206,53),(232,79),(244,78),(305,123),(240,99),(225,91),(213,93)]),
                     with: .color(color(0xFFC1B2,0xA488D8)))
        context.fill(polygon([(206,53),(186,84),(207,77),(216,87),(232,79)]), with: .color(.white.opacity(0.52)))
        context.fill(polygon([(405,163),(500,138),(536,145),(576,123),(645,67),(668,88),(696,95),
                              (724,117),(779,81),(800,83),(800,177)]),
                     with: gradient([color(0x6265C7,0x373C81),color(0xB087BA,0x675696)], 66, 162))
        context.fill(polygon([(645,67),(624,104),(602,111),(575,126)]), with: .color(color(0xFFBCAC,0xB47FBC)))

        // Lake with a broken reflection, framed by receding wooded slopes.
        let lake = CGRect(x: 0, y: point(0,154).y, width: size.width, height: size.height * 86/240)
        context.fill(Path(lake), with:
                        gradient([color(0xFFCEAD,0xDD99B1), color(0xA0CDF1,0x7E79C4), color(0x43A3CF,0x3768A1)], 154, 240))
        for i in 0..<26 {
            let y = CGFloat(156 + i * 3)
            let x = CGFloat(493 + (i*37 % 45) - i*3)
            let w = CGFloat(5 + (i*i*11 % 47))
            var glint = Path()
            glint.move(to: point(x-w, y))
            glint.addLine(to: point(x+w, y))
            context.stroke(glint, with: .color(.white.opacity(i % 3 == 0 ? 0.65 : 0.34)), lineWidth: 1.6*scale)
        }
        let left = polygon([(0,105),(70,86),(145,124),(200,116),(300,148),(365,155),(392,165),(0,168)])
        let right = polygon([(800,78),(750,99),(702,105),(634,133),(582,147),(548,162),(800,165)])
        context.fill(left, with: .color(color(0x5966B9,0x323879)))
        context.fill(right, with: .color(color(0x675BAE,0x473775)))

        func hillside(_ ridge: [(CGFloat, CGFloat)], base: CGFloat, fill: Color, trees: CGFloat) {
            guard let first = ridge.first, let last = ridge.last else { return }
            // Keep the ground and trees separate so opposing path windings cannot cut holes.
            context.fill(polygon(ridge + [(last.0,base),(first.0,base)]), with: .color(fill))
            var silhouette = Path()
            for (a,b) in zip(ridge, ridge.dropFirst()) {
                let count = max(1, Int(abs(b.0-a.0) / (trees * 0.26)))
                for i in 0..<count {
                    let offset = sin(CGFloat(i)*23.7 + a.0) * 0.26
                    let t = (CGFloat(i) + 0.5 + offset) / CGFloat(count)
                    let x = a.0 + (b.0-a.0)*t
                    let y = a.1 + (b.1-a.1)*t + 1
                    let h = trees * (0.4 + abs(sin(x*26.7)) * 0.6) * (0.24 + abs(x-400)/410)
                    let w = h * 0.22
                    if h < 12 {
                        silhouette.addPath(polygon([(x-w,y),(x,y-h),(x+w,y)]))
                    } else {
                        // Three tiers give the nearby pines a distinct silhouette.
                        silhouette.addPath(polygon([
                            (x-w,y),(x-w*0.43,y-h*0.36),(x-w*0.8,y-h*0.31),
                            (x-w*0.22,y-h*0.64),(x-w*0.5,y-h*0.58),(x,y-h),
                            (x+w*0.5,y-h*0.58),(x+w*0.22,y-h*0.64),(x+w*0.8,y-h*0.31),
                            (x+w*0.43,y-h*0.36),(x+w,y)
                        ]))
                    }
                }
            }
            context.fill(silhouette, with: .color(fill))
        }
        let mid = color(0x324C95,0x242B62)
        hillside([(0,122),(75,138),(135,120),(192,136),(238,165),(304,177),(330,184)], base: 184, fill: mid, trees: 14)
        hillside([(800,111),(718,135),(674,119),(642,124),(584,167),(542,181)], base: 181, fill: mid, trees: 14)
        let near = color(0x1C3679,0x151D48)
        hillside([(0,143),(58,166),(123,170),(170,191),(241,196),(296,212),(348,219)], base: 219, fill: near, trees: 28)
        hillside([(800,128),(763,157),(688,160),(618,190),(563,195),(516,206)], base: 206, fill: near, trees: 26)
        let foreground = color(0x122354,0x0C1332)
        hillside([(0,171),(72,195),(112,217),(180,225),(252,244)], base: 245, fill: foreground, trees: 55)
        hillside([(800,166),(729,190),(673,210),(629,217),(553,235),(492,244)], base: 245, fill: foreground, trees: 60)

        // The illustration never represents a measured location or traffic volume.
        let start = point(135, 117), end = point(660, 114)
        var route = Path()
        route.move(to: start)
        route.addQuadCurve(to: end, control: point(398, -58))
        let active = status == .connected
        let ink = active ? color(0x90FFE2,0x8BFFD8) : .white
        context.stroke(route, with: .color(ink.opacity(0.94)),
                       style: StrokeStyle(lineWidth: max(1.6, 2.7*scale), lineCap: .round,
                                          dash: active ? [] : [5*scale,8*scale], dashPhase: -phase*65*scale))
        for pin in [start,end] {
            context.fill(circle(pin, 23), with: .color(ink.opacity(0.21)))
            context.fill(circle(pin, 14), with: .color(ink.opacity(0.39)))
            context.fill(circle(pin, 9.5), with: .color(.white))
            context.fill(circle(pin, 5.2), with: .color(active ? .teal : .indigo))
        }
    }
}
