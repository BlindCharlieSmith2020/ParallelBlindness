import AVFoundation
import SwiftUI
import WebKit

/// Hosts the bundled 200-chapter game (game.html) and bridges it to
/// native speech and haptics.
struct GameWebView: UIViewRepresentable {
    @Binding var status: String

    func makeCoordinator() -> Coordinator {
        Coordinator(status: $status)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []

        let contentController = WKUserContentController()
        contentController.add(context.coordinator, name: "parallelNative")
        let bridge = WKUserScript(source: Self.bridgeScript,
                                  injectionTime: .atDocumentStart,
                                  forMainFrameOnly: true)
        contentController.addUserScript(bridge)
        configuration.userContentController = contentController

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.accessibilityLabel = "Parallel Blindness game"
        webView.accessibilityHint = "The full 200 chapter game. Swipe to move through controls, double tap to activate."
        context.coordinator.webView = webView

        if let url = Bundle.main.url(forResource: "game", withExtension: "html") {
            webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        } else {
            status = "Error: game.html is missing from the app bundle."
        }
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        @Binding var status: String
        weak var webView: WKWebView?

        init(status: Binding<String>) {
            _status = status
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            status = "Parallel Blindness loaded. All 200 chapters are in this app."
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            status = "Error loading the game: \(error.localizedDescription)"
        }

        func userContentController(_ userContentController: WKUserContentController,
                                   didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any],
                  let type = body["type"] as? String else { return }
            switch type {
            case "speak":
                let text = body["text"] as? String ?? ""
                let pitch = (body["pitch"] as? NSNumber)?.doubleValue ?? 1.0
                let rate = (body["rate"] as? NSNumber)?.doubleValue ?? 1.0
                let volume = (body["volume"] as? NSNumber)?.doubleValue ?? 1.0
                let voice = (body["voiceURI"] as? String) ?? (body["voice"] as? String)
                SpeechBridge.shared.speak(text: text, pitch: pitch, rate: rate,
                                          volume: volume, voiceName: voice)
            case "stopSpeech":
                SpeechBridge.shared.stop()
            case "pauseSpeech":
                SpeechBridge.shared.pause()
            case "resumeSpeech":
                SpeechBridge.shared.resume()
            case "haptic":
                Haptics.play(body["style"] as? String ?? "light", intensity: (body["intensity"] as? NSNumber)?.doubleValue ?? 1.0)
            default:
                break
            }
        }
    }

    /// Forwards the game's Web Speech calls to native AVSpeechSynthesizer
    /// and adds a light haptic tick to button presses.
    static var bridgeScript: String {
        let preferred = ["en-NZ", "en-AU", "en-GB", "en-IE", "en-US", "en-ZA", "en-IN"]
        let voices = AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix("en") }
            .sorted {
                let left = preferred.firstIndex(of: $0.language) ?? preferred.count
                let right = preferred.firstIndex(of: $1.language) ?? preferred.count
                if left != right { return left < right }
                if $0.language != $1.language { return $0.language < $1.language }
                return $0.name < $1.name
            }
            .map {
                [
                    "name": $0.name,
                    "lang": $0.language,
                    "voiceURI": $0.identifier,
                    "default": $0.language == "en-NZ",
                    "localService": true
                ] as [String: Any]
            }
        let voiceData = (try? JSONSerialization.data(withJSONObject: voices)) ?? Data("[]".utf8)
        let voiceJSON = String(data: voiceData, encoding: .utf8) ?? "[]"
        return """
    (function () {
      function post(payload) {
        try { window.webkit.messageHandlers.parallelNative.postMessage(payload); } catch (e) {}
      }
      window.parallelNative = {
        speak: function (text, pitch, rate) {
          post({type: 'speak', text: String(text || ''), pitch: pitch || 1, rate: rate || 1, volume: 1});
        },
        haptic: function (style, intensity) { post({type: 'haptic', style: style || 'light', intensity: intensity == null ? 1 : intensity}); }
      };
      if ('speechSynthesis' in window) {
        var synth = window.speechSynthesis;
        synth.speak = function (utterance) {
          post({
            type: 'speak',
            text: utterance ? String(utterance.text || '') : '',
            pitch: utterance && utterance.pitch ? utterance.pitch : 1,
            rate: utterance && utterance.rate ? utterance.rate : 1,
            volume: utterance && utterance.volume != null ? utterance.volume : 1,
            voice: utterance && utterance.voice ? String(utterance.voice.name || '') : '',
            voiceURI: utterance && utterance.voice ? String(utterance.voice.voiceURI || utterance.voice.name || '') : ''
          });
          if (utterance && utterance.onend) {
            var words = utterance.text ? utterance.text.split(/\\s+/).length : 1;
            setTimeout(function () { try { utterance.onend({}); } catch (e) {} },
                       Math.max(600, words * 320));
          }
        };
        synth.cancel = function () { post({type: 'stopSpeech'}); };
        synth.pause = function () { post({type: 'pauseSpeech'}); };
        synth.resume = function () { post({type: 'resumeSpeech'}); };
        synth.getVoices = function () {
          return \(voiceJSON);
        };
      }
      document.addEventListener('click', function (event) {
        var target = event.target;
        while (target && target !== document.body) {
          if (target.tagName === 'BUTTON' || target.tagName === 'A') {
            if (!window.PBHaptics) post({type: 'haptic', style: 'button', intensity: 1});
            break;
          }
          target = target.parentElement;
        }
      }, true);
    })();
    """
    }
}
