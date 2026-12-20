// TILTOTIL!! — native StoreKit 2 helper behind the `InAppStore` singleton.
//
// tools/ios-testflight.sh copies this file over the exported Xcode project's
// `TILTOTIL/dummy.swift` and makes `godot_apple_embedded_plugins_initialize()`
// (dummy.cpp) call `tiltotil_storekit_boot()` during engine startup, before
// any GDScript runs.
//
// The GDScript half (scripts/inapp_store.gd) is registered as Godot's
// `InAppStore` singleton. Both halves live in the same app sandbox and talk
// through JSON files in Godot's user:// folder (the app's Documents directory
// on iOS):
//
//   tiltotil_storekit/ready.json       written once at boot (protocol 1)
//   tiltotil_storekit/req_<seq>.json   request   {action, seq, product_id}  (Godot -> Swift)
//   tiltotil_storekit/events.jsonl     responses, one JSON object per line  (Swift -> Godot)
//
// Event contract (matches pro_store.gd NativeStoreKitBackend):
//   {"type":"purchase_completed","product_id":"...","receipt":""}
//   {"type":"purchase_error","product_id":"...","code":2,"message":"..."}
//   {"type":"restore_completed","products":[{"product_id":"...","receipt":""}]}
//   {"type":"restore_error","code":2,"message":"..."}
// codes: 1 = other error, 2 = user cancelled, 3 = product not found in the
// store, 4 = failed StoreKit verification, 5 = pending (Ask to Buy / SCA).
//
// v9: the same helper also presents the iOS share sheet (UIActivityViewController)
// for scripts/share_bridge.gd, using separate files in the same folder:
//   tiltotil_storekit/share_req_<seq>.json     {seq, text}          (Godot -> Swift)
//   tiltotil_storekit/share_events.jsonl       one JSON object per line (Swift -> Godot)
//   {"type":"share_presented","seq":n} / {"type":"share_closed","seq":n}
//   {"type":"share_error","seq":n,"message":"..."}
// The sheet is presented on the main thread with a popover anchor so it also
// works on iPad.
import Foundation
import StoreKit
import UIKit

final class TiltotilStoreKitBridge: @unchecked Sendable {
    static let shared = TiltotilStoreKitBridge()

    private let productID = "jp.signlink.Tiltotil.pro"
    private let folderName = "tiltotil_storekit"
    private var started = false
    private var processing = false
    private var timer: Timer?
    private var updatesTask: Task<Void, Never>?

    private var folderURL: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent(folderName, isDirectory: true)
    }

    private var readyURL: URL { folderURL.appendingPathComponent("ready.json") }
    private var eventsURL: URL { folderURL.appendingPathComponent("events.jsonl") }
    private var shareEventsURL: URL { folderURL.appendingPathComponent("share_events.jsonl") }
    private var sharing = false

    func start() {
        if !Thread.isMainThread {
            DispatchQueue.main.async { TiltotilStoreKitBridge.shared.start() }
            return
        }
        if started { return }
        started = true
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: folderURL, withIntermediateDirectories: true)
        } catch {
            NSLog("[TiltotilStoreKit] cannot create store folder: \(error)")
            return
        }
        // Fresh launch: drop stale requests and events from the previous session.
        if let items = try? fm.contentsOfDirectory(at: folderURL, includingPropertiesForKeys: nil) {
            for url in items {
                let name = url.lastPathComponent
                if name.hasPrefix("req_") || name == "events.jsonl"
                    || name.hasPrefix("share_req_") || name == "share_events.jsonl" {
                    try? fm.removeItem(at: url)
                }
            }
        }
        let ready = "{\"protocol\":1,\"native\":\"storekit2\",\"product_id\":\"\(productID)\"}\n"
        try? ready.write(to: readyURL, atomically: true, encoding: .utf8)

        // Finish transactions that arrive outside a purchase request (Ask to Buy
        // approval, app killed mid-purchase, purchase made on another device...).
        updatesTask = Task.detached { [weak self] in
            for await result in Transaction.updates {
                guard let self = self else { break }
                await self.handle(transactionUpdate: result)
            }
        }

        let t = Timer(timeInterval: 0.12, repeats: true) { [weak self] _ in
            self?.pollRequests()
            self?.pollShareRequests()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        pollRequests()
        pollShareRequests()
        NSLog("[TiltotilStoreKit] StoreKit 2 bridge started for \(productID)")
    }

    private func handle(transactionUpdate result: VerificationResult<Transaction>) async {
        switch result {
        case .verified(let transaction):
            let id = transaction.productID
            await transaction.finish()
            if id == productID {
                appendEvent(["type": "purchase_completed", "product_id": id, "receipt": ""])
            }
        case .unverified(let transaction, let error):
            if transaction.productID == productID {
                appendEvent(["type": "purchase_error", "product_id": productID, "code": 4,
                             "message": String(describing: error)])
            }
        }
    }

    private func pollRequests() {
        if processing { return }
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(at: folderURL, includingPropertiesForKeys: nil) else { return }
        let requests = items
            .filter { $0.lastPathComponent.hasPrefix("req_") && $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        guard let url = requests.first else { return }
        guard let data = try? Data(contentsOf: url),
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            try? fm.removeItem(at: url)
            return
        }
        try? fm.removeItem(at: url)
        let action = json["action"] as? String ?? ""
        let rawID = json["product_id"] as? String ?? ""
        let pid = rawID.isEmpty ? productID : rawID
        if #available(iOS 15.0, *) {
            switch action {
            case "purchase":
                processing = true
                Task { @MainActor [weak self] in
                    guard let self = self else { return }
                    await self.runPurchase(pid)
                    self.processing = false
                }
            case "restore":
                processing = true
                Task { @MainActor [weak self] in
                    guard let self = self else { return }
                    await self.runRestore(pid)
                    self.processing = false
                }
            default:
                break
            }
        }
    }

    @MainActor
    private func runPurchase(_ pid: String) async {
        if #available(iOS 15.0, *) {
            do {
                let products = try await Product.products(for: [pid])
                guard let product = products.first(where: { $0.id == pid }) else {
                    appendEvent(["type": "purchase_error", "product_id": pid, "code": 3,
                                 "message": "product_not_found"])
                    return
                }
                let result = try await product.purchase()
                switch result {
                case .success(let verification):
                    switch verification {
                    case .verified(let transaction):
                        await transaction.finish()
                        appendEvent(["type": "purchase_completed", "product_id": pid, "receipt": ""])
                    case .unverified(_, let error):
                        appendEvent(["type": "purchase_error", "product_id": pid, "code": 4,
                                     "message": String(describing: error)])
                    }
                case .userCancelled:
                    appendEvent(["type": "purchase_error", "product_id": pid, "code": 2,
                                 "message": "cancelled"])
                case .pending:
                    appendEvent(["type": "purchase_error", "product_id": pid, "code": 5,
                                 "message": "pending"])
                @unknown default:
                    appendEvent(["type": "purchase_error", "product_id": pid, "code": 1,
                                 "message": "unknown_result"])
                }
            } catch {
                appendEvent(["type": "purchase_error", "product_id": pid,
                             "code": self.errorCode(error), "message": self.errorMessage(error)])
            }
        }
    }

    @MainActor
    private func runRestore(_ pid: String) async {
        if #available(iOS 15.0, *) {
            do {
                try await AppStore.sync()
                var products: [[String: Any]] = []
                for await result in Transaction.currentEntitlements {
                    if case .verified(let transaction) = result, transaction.productID == pid {
                        products.append(["product_id": transaction.productID, "receipt": ""])
                        break
                    }
                }
                appendEvent(["type": "restore_completed", "products": products])
            } catch {
                appendEvent(["type": "restore_error",
                             "code": self.errorCode(error), "message": self.errorMessage(error)])
            }
        }
    }

    // MARK: - v9 share sheet (UIActivityViewController)

    private func pollShareRequests() {
        if sharing { return }
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(at: folderURL, includingPropertiesForKeys: nil) else { return }
        let requests = items
            .filter { $0.lastPathComponent.hasPrefix("share_req_") && $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        guard let url = requests.first else { return }
        guard let data = try? Data(contentsOf: url),
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            try? fm.removeItem(at: url)
            return
        }
        try? fm.removeItem(at: url)
        let seq = json["seq"] as? Int ?? 0
        let text = json["text"] as? String ?? ""
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            appendShareEvent(["type": "share_error", "seq": seq, "message": "empty_text"])
            return
        }
        sharing = true
        presentShare(text, seq: seq)
    }

    private func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let windows = scenes.flatMap { $0.windows }
        let window = windows.first(where: { $0.isKeyWindow }) ?? windows.first
        var top = window?.rootViewController
        while let presented = top?.presentedViewController {
            top = presented
        }
        if let nav = top as? UINavigationController { return nav.visibleViewController ?? nav }
        if let tab = top as? UITabBarController { return tab.selectedViewController ?? tab }
        return top
    }

    private func presentShare(_ text: String, seq: Int) {
        // UIActivityViewController must be presented from the main thread.
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            guard let host = self.topViewController(), host.presentedViewController == nil else {
                self.sharing = false
                self.appendShareEvent(["type": "share_error", "seq": seq, "message": "no_view_controller"])
                return
            }
            let sheet = UIActivityViewController(activityItems: [text], applicationActivities: nil)
            // iPad requires a popover anchor; pointing at the centre of the
            // hosting view avoids a crash without an arrow.
            if let pop = sheet.popoverPresentationController {
                pop.sourceView = host.view
                pop.sourceRect = CGRect(x: host.view.bounds.midX, y: host.view.bounds.midY, width: 0, height: 0)
                pop.permittedArrowDirections = []
            }
            sheet.completionWithItemsHandler = { [weak self] _, _, _, _ in
                guard let self = self else { return }
                self.sharing = false
                self.appendShareEvent(["type": "share_closed", "seq": seq])
            }
            host.present(sheet, animated: true) { [weak self] in
                self?.appendShareEvent(["type": "share_presented", "seq": seq])
            }
        }
    }

    private func appendShareEvent(_ event: [String: Any]) {
        guard JSONSerialization.isValidJSONObject(event),
              var data = try? JSONSerialization.data(withJSONObject: event, options: []) else { return }
        data.append(0x0A)
        let fm = FileManager.default
        if !fm.fileExists(atPath: shareEventsURL.path) {
            fm.createFile(atPath: shareEventsURL.path, contents: nil)
        }
        if let handle = try? FileHandle(forWritingTo: shareEventsURL) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        }
    }

    private func errorCode(_ error: Error) -> Int {
        let ns = error as NSError
        let cancelled = (ns.domain == "SKErrorDomain" && ns.code == 2)
            || String(describing: error).contains("userCancelled")
        return cancelled ? 2 : 1
    }

    private func errorMessage(_ error: Error) -> String {
        let ns = error as NSError
        return "\(ns.domain) \(ns.code): \(ns.localizedDescription)"
    }

    private func appendEvent(_ event: [String: Any]) {
        guard JSONSerialization.isValidJSONObject(event),
              var data = try? JSONSerialization.data(withJSONObject: event, options: []) else { return }
        data.append(0x0A)
        let fm = FileManager.default
        if !fm.fileExists(atPath: eventsURL.path) {
            fm.createFile(atPath: eventsURL.path, contents: nil)
        }
        if let handle = try? FileHandle(forWritingTo: eventsURL) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        }
    }
}

// Called from dummy.cpp: godot_apple_embedded_plugins_initialize() -> tiltotil_storekit_boot()
@_cdecl("tiltotil_storekit_boot")
public func tiltotilStoreKitBoot() {
    TiltotilStoreKitBridge.shared.start()
}
