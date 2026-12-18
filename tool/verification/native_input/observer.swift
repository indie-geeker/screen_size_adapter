// Read-only UITextInput observation; no runtime interception or geometry correction.
import Flutter
import UIKit

extension AppDelegate {
  func installNativeInputProbe() {
    let channel = FlutterMethodChannel(name: "adapter_selection/native", binaryMessenger: flutterEngine.binaryMessenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "snapshot" else { result(FlutterMethodNotImplemented); return }
      // Read-only UIKit geometry. No engine interception, KVC or output repair.
      var snapshot: [String: Any] = ["textInputFound": false]
      snapshot["engineBinaryPath"] = Bundle(for: FlutterViewController.self).executablePath
      let args = call.arguments as? [String: Any] ?? [:]
      func hostRect(_ rect: CGRect, _ view: UIView) -> [Double]? {
        let mapped = view.convert(rect, to: self?.window?.rootViewController?.view)
        let values = [mapped.minX, mapped.minY, mapped.maxX, mapped.maxY].map(Double.init)
        return values.allSatisfy { $0.isFinite } ? values : nil
      }
      func visit(_ view: UIView) {
        if view.isFirstResponder, let input = view as? UITextInput,
           let range = input.selectedTextRange {
          let rect = view.convert(input.caretRect(for: range.end), to: self?.window?.rootViewController?.view)
          snapshot["textInputFound"] = true
          if let fullRange = input.textRange(from: input.beginningOfDocument, to: input.endOfDocument) {
            snapshot["text"] = input.text(in: fullRange)
          }
          snapshot["caretNativeRect"] = [rect.minX, rect.minY, rect.maxX, rect.maxY]
          if let offset = args["offset"] as? Int,
             let position = input.position(from: input.beginningOfDocument, offset: offset) {
            snapshot["queryCaretNativeRect"] = hostRect(input.caretRect(for: position), view)
            snapshot["queryUtf16Offset"] = input.offset(from: input.beginningOfDocument, to: position)
          }
          if let start = args["selectionStart"] as? Int,
             let end = args["selectionEnd"] as? Int,
             let from = input.position(from: input.beginningOfDocument, offset: start),
             let to = input.position(from: input.beginningOfDocument, offset: end),
             let queried = input.textRange(from: from, to: to) {
            snapshot["selectionUtf16Start"] = input.offset(from: input.beginningOfDocument, to: from)
            snapshot["selectionUtf16End"] = input.offset(from: input.beginningOfDocument, to: to)
            snapshot["selectionNativeRects"] = input.selectionRects(for: queried).map { selection in
              return ["rect": hostRect(selection.rect, view) as Any,
                      "direction": selection.writingDirection.rawValue] as [String: Any]
            }
          }
          snapshot["markedTextPresent"] = input.markedTextRange != nil
          if let marked = input.markedTextRange {
            snapshot["composingNativeRect"] = hostRect(input.firstRect(for: marked), view)
          }
        }
        for child in view.subviews { visit(child) }
      }
      for scene in UIApplication.shared.connectedScenes {
        if let windowScene = scene as? UIWindowScene {
          for window in windowScene.windows { visit(window) }
        }
      }
      result(snapshot)
    }
  }
}
