import SwiftUI
import Translation

/// Runs the view's request on the translator of the device: nothing leaves the phone, and the system itself asks
/// before it downloads a language. `nil` means it could not.
@available(iOS 15.0, *)
struct KaraokeTranslator: ViewModifier {
    static var isAvailable: Bool {
        if #available(iOS 18.0, *) { return true }
        return false
    }

    let request: KaraokeTranslationRequest?
    let onResult: (KaraokeTranslationRequest, [Int: String]?) -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.modifier(KaraokeDeviceTranslator(request: request, onResult: onResult))
        } else {
            content
        }
    }
}

@available(iOS 18.0, *)
private struct KaraokeDeviceTranslator: ViewModifier {
    let request: KaraokeTranslationRequest?
    let onResult: (KaraokeTranslationRequest, [Int: String]?) -> Void

    @State private var configuration: TranslationSession.Configuration?

    func body(content: Content) -> some View {
        content
            .onChange(of: request, initial: true) { _, request in
                guard let request else {
                    configuration = nil
                    return
                }
                let source = Locale.Language(identifier: request.source)
                let target = Locale.Language(identifier: request.target)
                if configuration?.source == source, configuration?.target == target {
                    // The same languages again would not start a new task.
                    configuration?.invalidate()
                } else {
                    configuration = TranslationSession.Configuration(source: source, target: target)
                }
            }
            .translationTask(configuration) { session in
                guard let request, !Task.isCancelled else { return }
                // One call only: a session used after its view is gone stops the app.
                do {
                    let responses = try await session.translations(from: request.lines.map {
                        TranslationSession.Request(sourceText: $0.text, clientIdentifier: String($0.index))
                    })
                    var result: [Int: String] = [:]
                    for response in responses {
                        guard let index = response.clientIdentifier.flatMap(Int.init) else { continue }
                        result[index] = KaraokeTranslation.shown(response.targetText, of: response.sourceText)
                    }
                    writeDebugLog("[Karaoke] translated \(result.count)/\(request.lines.count) lines, \(request.source) to \(request.target)")
                    onResult(request, result)
                } catch {
                    guard !Task.isCancelled, !(error is CancellationError) else { return }
                    writeDebugLog("[Karaoke] no translation, \(request.source) to \(request.target): \(error)")
                    onResult(request, nil)
                }
            }
    }
}
