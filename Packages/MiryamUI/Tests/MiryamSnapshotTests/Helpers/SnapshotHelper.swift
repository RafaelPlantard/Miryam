#if os(iOS) || os(tvOS)
@_spi(Internals) import SnapshotTesting
import Foundation
import MiryamUI
import SwiftUI
import UIKit

@MainActor
enum SnapshotHelper {
// App Store screenshot sizes (logical points; pixel output = points × displayScale).
// iPhone Xr preset renders @3x → 1242×2688 px (matches the App Store 6.5" iPhone slot).
// iPad Pro 13" M4 logical (1032×1376) renders @2x → 2064×2752 px.
#if os(iOS)
    static let phoneConfig = ViewImageConfig.iPhoneXr(.portrait)
    static let padPortraitConfig = ViewImageConfig(size: CGSize(width: 1_032, height: 1_376))
    static let padLandscapeConfig = ViewImageConfig(size: CGSize(width: 1_376, height: 1_032))
#else
    static let phoneConfig = ViewImageConfig(size: CGSize(width: 414, height: 896))
    static let padPortraitConfig = ViewImageConfig(size: CGSize(width: 1_032, height: 1_376))
    static let padLandscapeConfig = ViewImageConfig(size: CGSize(width: 1_376, height: 1_032))
#endif
#if os(tvOS)
    static let tvConfig = ViewImageConfig.tv
#else
    static let tvConfig = ViewImageConfig(size: CGSize(width: 1_920, height: 1_080))
#endif
    /// Traits pinned so that references do not depend on the simulator running the tests:
    /// an iPhone would render iPad views @3x and with its own size classes, which also
    /// change with its orientation.
    static let padTraits = UITraitCollection { traits in
        traits.displayScale = 2
        traits.displayGamut = .SRGB
        traits.userInterfaceIdiom = .pad
        traits.horizontalSizeClass = .regular
        traits.verticalSizeClass = .regular
    }

    static let tvTraits = UITraitCollection { traits in
        traits.displayScale = 1
        traits.displayGamut = .SRGB
    }
    static let watchSize = CGSize(width: 198, height: 242)
    static let carPlaySize = CGSize(width: 1_280, height: 720)

    enum Presentation: Sendable {
        case fullScreen
        case bottomSheet(height: CGFloat, cornerRadius: CGFloat = 16, dimOpacity: Double = 0.86)
        case centeredPopover(
            size: CGSize,
            cornerRadius: CGFloat = 20,
            dimOpacity: Double = 0.18
        )
    }

    /// Determines the record mode from the `SNAPSHOT_RECORD` environment variable.
    ///
    /// Set `SNAPSHOT_RECORD=1` or `SNAPSHOT_RECORD=all` to re-record every snapshot.
    /// Set `SNAPSHOT_RECORD=missing` to record only missing snapshots.
    /// When unset or empty the caller-supplied `record` parameter is used as-is.
    private static var environmentRecordMode: SnapshotTestingConfiguration.Record? = {
        guard let value = ProcessInfo.processInfo.environment["SNAPSHOT_RECORD"]?.lowercased(),
              !value.isEmpty
        else { return nil }
        switch value {
        case "1", "true", "all": return .all
        case "missing": return .missing
        case "failed": return .failed
        case "0", "false", "never": return .never
        default: return nil
        }
    }()

    private static var isHostPrepared = false

    /// Removes state the host app and the simulator would otherwise leak into snapshots.
    private static func prepareHost() {
        guard !isHostPrepared else { return }
        isHostPrepared = true

        // The host app registers the fonts asynchronously, so tests could run before it.
        FontRegistration.registerFonts()

        #if os(iOS)
            // UI tests may leave the simulator in landscape, which changes safe areas.
            guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: .portrait))
            let deadline = Date(timeIntervalSinceNow: 5)
            while !scene.effectiveGeometry.interfaceOrientation.isPortrait, Date() < deadline {
                RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
            }
        #endif
    }

    /// Lays the controller out in a window and lets SwiftUI apply the preferences it only
    /// resolves after the first pass. Without this, a navigation bar hidden with
    /// `toolbar(.hidden)` still takes up space in the snapshot.
    private static func settle(_ controller: UIViewController) {
        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = controller
        window.isHidden = false
        window.layoutIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
        window.layoutIfNeeded()
        window.isHidden = true
        window.rootViewController = nil
    }

    /// Wraps a SwiftUI view in a UIHostingController configured for snapshot testing.
    static func hostingController<V: View>(
        for view: V,
        interfaceStyle: UIUserInterfaceStyle = .light,
        presentation: Presentation = .fullScreen,
        canvasSize: CGSize? = nil
    ) -> UIHostingController<AnyView> {
        prepareHost()
        let rootView = AnyView(wrap(view, presentation: presentation, canvasSize: canvasSize))
        let controller = UIHostingController(rootView: rootView)
        controller.overrideUserInterfaceStyle = interfaceStyle
        #if os(tvOS)
            // The focus engine picks an element a moment after the view enters the window, so a
            // slow run would show it highlighted. Nothing can take focus without interaction.
            controller.view.isUserInteractionEnabled = false
        #endif
        if let canvasSize {
            controller.view.bounds = CGRect(origin: .zero, size: canvasSize)
            controller.preferredContentSize = canvasSize
        }
        return controller
    }

    @ViewBuilder
    private static func wrap<V: View>(
        _ view: V,
        presentation: Presentation,
        canvasSize: CGSize?
    ) -> some View {
        switch presentation {
        case .fullScreen:
            view
        case let .bottomSheet(height, cornerRadius, dimOpacity):
            ZStack(alignment: .bottom) {
                Color.black.opacity(dimOpacity)

                view
                    .frame(maxWidth: .infinity, alignment: .top)
                    .frame(height: height, alignment: .top)
                    .clipShape(
                        UnevenRoundedRectangle(
                            topLeadingRadius: cornerRadius,
                            topTrailingRadius: cornerRadius
                        )
                    )
            }
            .frame(
                width: canvasSize?.width,
                height: canvasSize?.height,
                alignment: .bottom
            )
            .ignoresSafeArea()
        case let .centeredPopover(size, cornerRadius, dimOpacity):
            ZStack {
                Color.black.opacity(dimOpacity)

                view
                    .frame(width: size.width, height: size.height, alignment: .top)
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                    .shadow(color: .black.opacity(0.18), radius: 24, y: 8)
            }
            .frame(
                width: canvasSize?.width,
                height: canvasSize?.height,
                alignment: .center
            )
            .ignoresSafeArea()
        }
    }

    private static func performSnapshot<Value, Format>(
        of value: @autoclosure () throws -> Value,
        as snapshotting: Snapshotting<Value, Format>,
        named name: String? = nil,
        record: SnapshotTestingConfiguration.Record? = nil,
        timeout: TimeInterval = 5,
        fileID: StaticString = #fileID,
        file filePath: StaticString = #filePath,
        testName: String = #function,
        line: UInt = #line,
        column: UInt = #column
    ) {
        let fileUrl = URL(fileURLWithPath: "\(filePath)", isDirectory: false)
        let fileName = fileUrl.deletingPathExtension().lastPathComponent
        let snapshotDir = fileUrl
            .deletingLastPathComponent()
            .appendingPathComponent("__Snapshots__")
            .appendingPathComponent(fileName)
            .path

        let failure = verifySnapshot(
            of: try value(),
            as: snapshotting,
            named: name,
            // Environment variable overrides the caller-supplied record parameter.
            record: Self.environmentRecordMode ?? record,
            snapshotDirectory: snapshotDir,
            timeout: timeout,
            fileID: fileID,
            file: filePath,
            testName: testName,
            line: line,
            column: column
        )
        guard let message = failure else { return }
        // Only an explicit SNAPSHOT_RECORD run may ignore the message. The caller's
        // `record: false` must not: it means `.missing`, not `.never`, so ignoring
        // every other mode here would hide real mismatches.
        if let recordMode = Self.environmentRecordMode, recordMode != .never {
            return
        }
        recordIssue(
            message,
            fileID: fileID,
            filePath: filePath,
            line: line,
            column: column
        )
    }

    /// Asserts a snapshot with an explicit `snapshotDirectory` computed from `#filePath`.
    ///
    /// Workaround for SnapshotTesting path resolution issues when test sources
    /// live inside SPM packages but the test target is generated by XcodeGen.
    /// See: https://github.com/pointfreeco/swift-snapshot-testing/discussions/553
    static func assertSnapshot<Value, Format>(
        of value: @autoclosure () throws -> Value,
        as snapshotting: Snapshotting<Value, Format>,
        named name: String? = nil,
        record: SnapshotTestingConfiguration.Record? = nil,
        timeout: TimeInterval = 5,
        fileID: StaticString = #fileID,
        file filePath: StaticString = #filePath,
        testName: String = #function,
        line: UInt = #line,
        column: UInt = #column
    ) {
        performSnapshot(
            of: try value(),
            as: snapshotting,
            named: name,
            record: record,
            timeout: timeout,
            fileID: fileID,
            file: filePath,
            testName: testName,
            line: line,
            column: column
        )
    }

    static func assertSnapshot(
        of value: @autoclosure () throws -> UIViewController,
        as snapshotting: Snapshotting<UIViewController, UIImage>,
        named name: String? = nil,
        record: SnapshotTestingConfiguration.Record? = nil,
        timeout: TimeInterval = 5,
        fileID: StaticString = #fileID,
        file filePath: StaticString = #filePath,
        testName: String = #function,
        line: UInt = #line,
        column: UInt = #column
    ) {
        let controller: UIViewController
        do {
            controller = try value()
        } catch {
            recordIssue(
                "Failed to build snapshot controller: \(error)",
                fileID: fileID,
                filePath: filePath,
                line: line,
                column: column
            )
            return
        }

        settle(controller)

        performSnapshot(
            of: controller,
            as: snapshotting,
            named: name,
            record: record,
            timeout: timeout,
            fileID: fileID,
            file: filePath,
            testName: testName,
            line: line,
            column: column
        )
    }
}

#endif // os(iOS) || os(tvOS)
