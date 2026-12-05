// FA Chat — app i vërtetë për iPhone që hap chatin e FA Distribution.
//
// Pse app dhe jo faqja e ruajtur në ekran: brenda një app-i të vërtetë, me
// "audio" te UIBackgroundModes (shih project.yml), iPhone-i e lë mikrofonin
// e thirrjes të punojë edhe kur del te një app tjetër. Chati vetë është
// i njëjti — app-i thjesht e hap atë.

import UIKit
import WebKit
import AVKit
import AVFoundation

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication,
                      didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let w = UIWindow(frame: UIScreen.main.bounds)
        w.rootViewController = ChatViewController()
        w.makeKeyAndVisible()
        window = w
        return true
    }
}

// MARK: - Adresa e serverit

enum Serveri {
    private static let celesi = "fa_server_adresa"

    static var adresa: String? {
        get { UserDefaults.standard.string(forKey: celesi) }
        set { UserDefaults.standard.set(newValue, forKey: celesi) }
    }

    /// "pc.tailnet.ts.net:3000" → "https://pc.tailnet.ts.net:3000/?chat"
    static func urlEChatit(nga teksti: String) -> URL? {
        var t = teksti.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return nil }
        if !t.lowercased().hasPrefix("http://") && !t.lowercased().hasPrefix("https://") {
            t = "https://" + t
        }
        guard var k = URLComponents(string: t), k.host != nil else { return nil }
        if k.path.isEmpty || k.path == "/" {
            k.path = "/"
            if k.query == nil || k.query?.isEmpty == true { k.query = "chat" }
        }
        return k.url
    }
}

// MARK: - Ekrani kryesor

final class ChatViewController: UIViewController, WKUIDelegate, WKNavigationDelegate, WKScriptMessageHandler {
    private var webView: WKWebView!
    private var pip: DritarjaEThirrjes?
    private let ngjyra = UIColor(red: 0.043, green: 0.122, blue: 0.114, alpha: 1)
    private var paneli: UIView?

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = ngjyra

        let c = WKWebViewConfiguration()
        c.allowsInlineMediaPlayback = true
        c.allowsPictureInPictureMediaPlayback = true
        c.mediaTypesRequiringUserActionForPlayback = []
        c.preferences.javaScriptCanOpenWindowsAutomatically = true
        c.websiteDataStore = .default()
        // Chati e njeh që është brenda app-it (p.sh. s'i thotë tjetrit "u largua"
        // kur del, sepse zëri vazhdon).
        c.applicationNameForUserAgent = "Mobile/15E148 FAChatApp/1"
        // Chati i dërgon këtu pamjet e videos së tjetrit për dritaren e vogël.
        c.userContentController.add(self, name: "faPip")
        // Kur je jashtë app-it gjatë video-thirrjes, iPhone-i e ngadalëson
        // chatin (kohëmatësit) dhe pamjet e dritares së vogël ngrijnë.
        // Këto cilësime të WebKit-it e ndalojnë ngadalësimin.
        DritarjaEThirrjes.paNgadalesim(c.preferences)

        let wv = WKWebView(frame: .zero, configuration: c)
        wv.translatesAutoresizingMaskIntoConstraints = false
        wv.uiDelegate = self
        wv.navigationDelegate = self
        wv.isOpaque = false
        wv.backgroundColor = ngjyra
        wv.scrollView.backgroundColor = ngjyra
        wv.scrollView.bounces = false
        wv.scrollView.contentInsetAdjustmentBehavior = .never
        wv.allowsBackForwardNavigationGestures = false
        if #available(iOS 16.4, *) { wv.isInspectable = true }
        view.addSubview(wv)
        NSLayoutConstraint.activate([
            wv.topAnchor.constraint(equalTo: view.topAnchor),
            wv.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            wv.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            wv.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
        webView = wv
        wv.fshihShiritinMeShigjeta()
        pip = DritarjaEThirrjes(brenda: view)

        // Tre gishta mbi ekran për 2 sekonda → ndrysho adresën e serverit.
        let g = UILongPressGestureRecognizer(target: self, action: #selector(ndryshoAdresen(_:)))
        g.numberOfTouchesRequired = 3
        g.minimumPressDuration = 2
        g.cancelsTouchesInView = false
        view.addGestureRecognizer(g)

        // Kur del nga app-i gjatë video-thirrjes → videoja e tjetrit kalon në
        // dritaren e vogël (Picture in Picture). Kur kthehesh → mbyllet.
        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(poLargohet),
                       name: UIApplication.willResignActiveNotification, object: nil)
        nc.addObserver(self, selector: #selector(uKthye),
                       name: UIApplication.didBecomeActiveNotification, object: nil)

        if let a = Serveri.adresa, let u = Serveri.urlEChatit(nga: a) {
            wv.load(URLRequest(url: u))
        } else {
            shfaqPanelin(gabim: nil)
        }
    }

    @objc private func poLargohet() {
        // Video-thirrje aktive → dritarja e vogël hapet vetë, pa klikuar.
        _ = pip?.hapNeseAktive()
        webView?.evaluateJavaScript("window.__faApp && window.__faApp('largohet')", completionHandler: nil)
    }

    @objc private func uKthye() {
        pip?.mbyllDritaren()
        webView?.evaluateJavaScript("window.__faApp && window.__faApp('aktiv')", completionHandler: nil)
    }

    // MARK: Mesazhet nga chati (dritarja e vogël e video-thirrjes)

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "faPip", let d = message.body as? [String: Any],
              let lloji = d["lloji"] as? String, let pip = pip else { return }
        switch lloji {
        case "nis": pip.nis()
        case "ndal": pip.ndal()
        case "korniza": if let j = d["jpg"] as? String { pip.korniza(j) }
        case "hap":
            let arsye = pip.hapDritaren()
            if let a = arsye {
                let js = "window.__faPipGjendja && window.__faPipGjendja(" + DritarjaEThirrjes.jsString(a) + ")"
                webView?.evaluateJavaScript(js, completionHandler: nil)
            }
        default: break
        }
    }

    @objc private func ndryshoAdresen(_ g: UILongPressGestureRecognizer) {
        if g.state == .began { shfaqPanelin(gabim: nil) }
    }

    // MARK: Paneli i adresës

    private func shfaqPanelin(gabim: String?) {
        paneli?.removeFromSuperview()

        let p = UIView()
        p.translatesAutoresizingMaskIntoConstraints = false
        p.backgroundColor = ngjyra
        view.addSubview(p)
        NSLayoutConstraint.activate([
            p.topAnchor.constraint(equalTo: view.topAnchor),
            p.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            p.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            p.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])

        let titulli = UILabel()
        titulli.text = "FA Chat"
        titulli.font = .systemFont(ofSize: 30, weight: .heavy)
        titulli.textColor = .white

        let shpjegimi = UILabel()
        shpjegimi.text = "Shkruaj adresën e serverit — e njëjta që e hap chatin në Safari."
        shpjegimi.numberOfLines = 0
        shpjegimi.font = .systemFont(ofSize: 15)
        shpjegimi.textColor = UIColor(white: 1, alpha: 0.75)

        let fusha = UITextField()
        fusha.placeholder = "p.sh. zyra.tailnet.ts.net:3000"
        fusha.text = Serveri.adresa
        fusha.keyboardType = .URL
        fusha.autocapitalizationType = .none
        fusha.autocorrectionType = .no
        fusha.textContentType = .URL
        fusha.borderStyle = .roundedRect
        fusha.font = .systemFont(ofSize: 17)
        fusha.clearButtonMode = .whileEditing
        fusha.heightAnchor.constraint(equalToConstant: 48).isActive = true
        fusha.accessibilityLabel = "Adresa e serverit"

        let gabimi = UILabel()
        gabimi.text = gabim
        gabimi.isHidden = (gabim == nil)
        gabimi.numberOfLines = 0
        gabimi.font = .systemFont(ofSize: 14)
        gabimi.textColor = UIColor(red: 1, green: 0.55, blue: 0.55, alpha: 1)

        let butoni = UIButton(type: .system)
        butoni.setTitle("Lidhu", for: .normal)
        butoni.titleLabel?.font = .systemFont(ofSize: 18, weight: .bold)
        butoni.backgroundColor = UIColor(red: 0.486, green: 0.227, blue: 0.929, alpha: 1)
        butoni.setTitleColor(.white, for: .normal)
        butoni.layer.cornerRadius = 12
        butoni.heightAnchor.constraint(equalToConstant: 50).isActive = true
        butoni.addAction(UIAction { [weak self, weak fusha, weak gabimi] _ in
            guard let self = self else { return }
            let t = fusha?.text ?? ""
            guard let u = Serveri.urlEChatit(nga: t) else {
                gabimi?.text = "Adresa nuk duket e saktë."
                gabimi?.isHidden = false
                return
            }
            Serveri.adresa = t.trimmingCharacters(in: .whitespacesAndNewlines)
            fusha?.resignFirstResponder()
            self.paneli?.removeFromSuperview()
            self.paneli = nil
            self.webView.load(URLRequest(url: u))
        }, for: .touchUpInside)

        let ndihma = UILabel()
        ndihma.text = "Më vonë: tre gishta mbi ekran për 2 sekonda e hap prapë këtë faqe."
        ndihma.numberOfLines = 0
        ndihma.font = .systemFont(ofSize: 13)
        ndihma.textColor = UIColor(white: 1, alpha: 0.5)

        let s = UIStackView(arrangedSubviews: [titulli, shpjegimi, fusha, gabimi, butoni, ndihma])
        s.axis = .vertical
        s.spacing = 14
        s.setCustomSpacing(26, after: shpjegimi)
        s.translatesAutoresizingMaskIntoConstraints = false
        p.addSubview(s)
        NSLayoutConstraint.activate([
            s.leadingAnchor.constraint(equalTo: p.leadingAnchor, constant: 24),
            s.trailingAnchor.constraint(equalTo: p.trailingAnchor, constant: -24),
            s.topAnchor.constraint(equalTo: p.safeAreaLayoutGuide.topAnchor, constant: 60),
        ])
        paneli = p
    }

    // MARK: Leja për mikrofon dhe kamerë — jepet pa pyetur sërish

    @available(iOS 15.0, *)
    func webView(_ webView: WKWebView,
                 requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                 initiatedByFrame frame: WKFrameInfo,
                 type: WKMediaCaptureType,
                 decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        decisionHandler(.grant)
    }

    // MARK: Dritaret alert / confirm / prompt të chatit

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let a = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler() })
        present(a, animated: true)
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let a = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Anulo", style: .cancel) { _ in completionHandler(false) })
        a.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(true) })
        present(a, animated: true)
    }

    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String,
                 defaultText: String?, initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping (String?) -> Void) {
        let a = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
        a.addTextField { $0.text = defaultText }
        a.addAction(UIAlertAction(title: "Anulo", style: .cancel) { _ in completionHandler(nil) })
        a.addAction(UIAlertAction(title: "OK", style: .default) { [weak a] _ in
            completionHandler(a?.textFields?.first?.text)
        })
        present(a, animated: true)
    }

    // MARK: Linket — ato jashtë serverit hapen në Safari

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let u = navigationAction.request.url { UIApplication.shared.open(u) }
        return nil
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let u = navigationAction.request.url else { decisionHandler(.allow); return }
        let skema = (u.scheme ?? "").lowercased()
        if skema != "http" && skema != "https" && skema != "about" && skema != "blob" && skema != "data" {
            UIApplication.shared.open(u)
            decisionHandler(.cancel)
            return
        }
        let hostiIServerit = Serveri.adresa.flatMap { Serveri.urlEChatit(nga: $0)?.host }
        if navigationAction.navigationType == .linkActivated,
           navigationAction.targetFrame?.isMainFrame ?? true,
           let h = u.host, let hs = hostiIServerit, h != hs {
            UIApplication.shared.open(u)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    // MARK: Serveri s'u gjet

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        let e = error as NSError
        if e.code == NSURLErrorCancelled { return }
        shfaqPanelin(gabim: "Serveri nuk u hap: \(e.localizedDescription)\nA je i lidhur me Tailscale / internet?")
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        webView.reload()
    }
}

// MARK: - Pa shiritin me ⌃ ⌄ ✓ mbi tastierë

private final class PaShirit: NSObject {
    @objc var inputAccessoryView: AnyObject? { return nil }
}

extension WKWebView {
    /// Heq shiritin me shigjeta dhe ✓ që iPhone-i e vë mbi tastierë.
    /// Nëse ndonjë version i iOS s'e lejon, thjesht s'ndodh asgjë.
    func fshihShiritinMeShigjeta() {
        guard let pamja = scrollView.subviews.first(where: {
            String(describing: type(of: $0)).hasPrefix("WKContent")
        }) else { return }
        guard let klasaVjeter = object_getClass(pamja) else { return }
        let emri = "\(NSStringFromClass(klasaVjeter))_FAPaShirit"
        var klasaRe: AnyClass? = NSClassFromString(emri)
        if klasaRe == nil, let k = objc_allocateClassPair(klasaVjeter, emri, 0) {
            if let m = class_getInstanceMethod(PaShirit.self, #selector(getter: PaShirit.inputAccessoryView)) {
                class_addMethod(k, #selector(getter: UIResponder.inputAccessoryView),
                                method_getImplementation(m), method_getTypeEncoding(m))
            }
            objc_registerClassPair(k)
            klasaRe = k
        }
        if let k = klasaRe { object_setClass(pamja, k) }
    }
}

// MARK: - Dritarja e vogël e video-thirrjes (Picture in Picture, si te FaceTime)

/// Shfaq videon e tjetrit në dritaren e vogël të iPhone-it kur del nga app-i.
/// Pamjet vijnë nga chati (JPEG, ~12 në sekondë) dhe vihen në një
/// AVSampleBufferDisplayLayer brenda dritares së thirrjes së Apple-it.
final class DritarjaEThirrjes: NSObject, AVPictureInPictureControllerDelegate {
    private final class PamjaEShtreses: UIView {
        override class var layerClass: AnyClass { AVSampleBufferDisplayLayer.self }
        var shtresa: AVSampleBufferDisplayLayer { layer as! AVSampleBufferDisplayLayer }
    }

    private let burimi = UIView()
    private let pamja = PamjaEShtreses()
    private let permbajtja = AVPictureInPictureVideoCallViewController()
    private var kontrolluesi: AVPictureInPictureController?
    private let radha = DispatchQueue(label: "fa.pip.kornizat")
    private var madhesia = CGSize(width: 360, height: 640)

    init(brenda pamjaKryesore: UIView) {
        super.init()
        // Pamja nga e cila "fluturon" dritarja: e padukshme, mbi gjithë ekranin.
        burimi.frame = pamjaKryesore.bounds
        burimi.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        burimi.isUserInteractionEnabled = false
        burimi.backgroundColor = .clear
        pamjaKryesore.addSubview(burimi)

        pamja.frame = permbajtja.view.bounds
        pamja.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        pamja.backgroundColor = .black
        pamja.shtresa.videoGravity = .resizeAspect
        permbajtja.view.backgroundColor = .black
        permbajtja.view.addSubview(pamja)
        permbajtja.preferredContentSize = madhesia
    }

    func nis() {
        guard kontrolluesi == nil, AVPictureInPictureController.isPictureInPictureSupported() else { return }
        let burimiIThirrjes = AVPictureInPictureController.ContentSource(
            activeVideoCallSourceView: burimi, contentViewController: permbajtja)
        let k = AVPictureInPictureController(contentSource: burimiIThirrjes)
        k.canStartPictureInPictureAutomaticallyFromInline = true
        k.delegate = self
        kontrolluesi = k
    }

    func ndal() {
        kontrolluesi?.stopPictureInPicture()
        kontrolluesi = nil
        radha.async { [weak self] in self?.pamja.shtresa.flushAndRemoveImage() }
    }

    /// Kthen arsyen nëse dritarja s'mund të hapet tani.
    func hapDritaren() -> String? {
        if kontrolluesi == nil { nis() }
        guard let k = kontrolluesi else { return "Ky iPhone s'e lejon dritaren e vogël." }
        if k.isPictureInPictureActive { return nil }
        guard k.isPictureInPicturePossible else { return "Dritarja s'mund të hapet ende — prit 1-2 sekonda dhe provo prapë." }
        k.startPictureInPicture()
        return nil
    }

    /// Hapet vetëm nëse ka video-thirrje (chati ka thënë "nis").
    func hapNeseAktive() -> Bool {
        guard let k = kontrolluesi, !k.isPictureInPictureActive, k.isPictureInPicturePossible else { return false }
        k.startPictureInPicture()
        return true
    }

    /// Ndalon ngadalësimin e kohëmatësve të faqes kur app-i është jashtë.
    /// Janë cilësime të brendshme të WebKit-it: provohen vetëm nëse ekzistojnë.
    static func paNgadalesim(_ p: WKPreferences) {
        let cilesimet = [
            "hiddenPageDOMTimerThrottlingEnabled",
            "hiddenPageDOMTimerThrottlingAutoIncreases",
            "pageVisibilityBasedProcessSuppressionEnabled",
        ]
        for c in cilesimet {
            let setter = "_set" + c.prefix(1).uppercased() + c.dropFirst() + ":"
            if p.responds(to: NSSelectorFromString(setter)) {
                p.setValue(false, forKey: c)
            }
        }
    }

    func mbyllDritaren() {
        if kontrolluesi?.isPictureInPictureActive == true { kontrolluesi?.stopPictureInPicture() }
    }

    func korniza(_ dataURL: String) {
        radha.async { [weak self] in
            guard let self = self,
                  let i = dataURL.range(of: "base64,")?.upperBound,
                  let te = Data(base64Encoded: String(dataURL[i...])),
                  let foto = UIImage(data: te)?.cgImage,
                  let pb = Self.pixelBuffer(nga: foto),
                  let sb = Self.sampleBuffer(nga: pb) else { return }
            let shtresa = self.pamja.shtresa
            if shtresa.status == .failed { shtresa.flush() }
            shtresa.enqueue(sb)
            let m = CGSize(width: foto.width, height: foto.height)
            if m != self.madhesia {
                self.madhesia = m
                DispatchQueue.main.async { self.permbajtja.preferredContentSize = m }
            }
        }
    }

    // Kur prek dritaren dhe kthehesh në app.
    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                    restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping (Bool) -> Void) {
        completionHandler(true)
    }

    private static func pixelBuffer(nga foto: CGImage) -> CVPixelBuffer? {
        let w = foto.width, h = foto.height
        let atr: [CFString: Any] = [
            kCVPixelBufferCGImageCompatibilityKey: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey: true,
            kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary,
        ]
        var pb: CVPixelBuffer?
        guard CVPixelBufferCreate(kCFAllocatorDefault, w, h, kCVPixelFormatType_32BGRA,
                                  atr as CFDictionary, &pb) == kCVReturnSuccess, let b = pb else { return nil }
        CVPixelBufferLockBaseAddress(b, [])
        defer { CVPixelBufferUnlockBaseAddress(b, []) }
        guard let ctx = CGContext(data: CVPixelBufferGetBaseAddress(b), width: w, height: h,
                                  bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(b),
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { return nil }
        ctx.draw(foto, in: CGRect(x: 0, y: 0, width: w, height: h))
        return b
    }

    private static func sampleBuffer(nga pb: CVPixelBuffer) -> CMSampleBuffer? {
        var fd: CMVideoFormatDescription?
        guard CMVideoFormatDescriptionCreateForImageBuffer(allocator: kCFAllocatorDefault, imageBuffer: pb,
                                                           formatDescriptionOut: &fd) == noErr, let f = fd else { return nil }
        var koha = CMSampleTimingInfo(duration: .invalid,
                                      presentationTimeStamp: CMClockGetTime(CMClockGetHostTimeClock()),
                                      decodeTimeStamp: .invalid)
        var sb: CMSampleBuffer?
        guard CMSampleBufferCreateReadyWithImageBuffer(allocator: kCFAllocatorDefault, imageBuffer: pb,
                                                       formatDescription: f, sampleTiming: &koha,
                                                       sampleBufferOut: &sb) == noErr, let s = sb else { return nil }
        if let a = CMSampleBufferGetSampleAttachmentsArray(s, createIfNecessary: true), CFArrayGetCount(a) > 0 {
            let d = unsafeBitCast(CFArrayGetValueAtIndex(a, 0), to: CFMutableDictionary.self)
            CFDictionarySetValue(d, Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
                                 Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
        }
        return s
    }

    static func jsString(_ t: String) -> String {
        let d = (try? JSONSerialization.data(withJSONObject: [t])) ?? Data("[\"\"]".utf8)
        let s = String(data: d, encoding: .utf8) ?? "[\"\"]"
        return String(s.dropFirst().dropLast())
    }
}
