import SwiftUI
import UIKit

/// 允许 App 在运行时切横竖屏（播放页按需锁定/切换）
final class OrientationManager {
    static let shared = OrientationManager()
    var mask: UIInterfaceOrientationMask = .allButUpsideDown

    func set(_ m: UIInterfaceOrientationMask) {
        mask = m
        if #available(iOS 16.0, *) {
            UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .forEach { $0.keyWindow?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations() }
        } else {
            UIDevice.current.setValue(m == .landscape ? UIInterfaceOrientation.landscapeRight.rawValue
                                                      : UIInterfaceOrientation.portrait.rawValue,
                                      forKey: "orientation")
            UINavigationController.attemptRotationToDeviceOrientation()
        }
    }

    func toggle() {
        let isLandscape = UIScreen.main.bounds.width > UIScreen.main.bounds.height
        set(isLandscape ? .portrait : .landscape)
        if #available(iOS 16.0, *) {
            guard let scene = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene }).first else { return }
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: isLandscape ? .portrait : .landscapeRight)) { _ in }
        }
    }

    func forceLandscape() {
        set(.landscape)
        if #available(iOS 16.0, *) {
            guard let scene = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene }).first else { return }
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight)) { _ in }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        OrientationManager.shared.mask
    }
}

@main
struct FlashLiteApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            LibraryView()
                .preferredColorScheme(.dark)
        }
    }
}