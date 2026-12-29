import UIKit
import AVFoundation
import CoreImage

final class ScannerViewController: UIViewController, AVCaptureMetadataOutputObjectsDelegate, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "yb.scan.session")
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private var configured = false
    private var handled = false
    private let frameView = UIView()
    private let hintLabel = YBLabel("将曲谱二维码放入框内，即可自动识别", size: 13, weight: .medium, color: .white, lines: 0, align: .center)
    private let photoButton = YBButton(title: "从相册选择", bg: UIColor(white: 0, alpha: 0.45), fg: .white, fontSize: 13, height: 40, corner: 20)
    private let torchButton = YBButton(icon: "flashlight.off.fill", title: "手电筒", tint: .white, bg: UIColor(white: 0, alpha: 0.45), fontSize: 13, height: 40, padded: true)
    private var torchOn = false
    private var statusView: UIView?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        navigationItem.title = ""
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.leftBarButtonItem = UIBarButtonItem(image: UIImage(systemName: "xmark"), style: .plain, target: self, action: #selector(close))
        navigationController?.navigationBar.tintColor = .white
        navigationController?.navigationBar.setBackgroundImage(UIImage(), for: .default)
        navigationController?.navigationBar.shadowImage = UIImage()
        navigationController?.navigationBar.isTranslucent = true

        frameView.translatesAutoresizingMaskIntoConstraints = false
        frameView.backgroundColor = .clear
        frameView.layer.borderColor = YBTheme.signal.resolved().cgColor
        frameView.layer.borderWidth = 2
        frameView.layer.cornerRadius = YBTheme.radiusL
        view.addSubview(frameView)

        hintLabel.translatesAutoresizingMaskIntoConstraints = true
        view.addSubview(hintLabel)
        photoButton.onTap = { [weak self] in self?.pickFromLibrary() }
        view.addSubview(photoButton)
        torchButton.onTap = { [weak self] in self?.toggleTorch() }
        view.addSubview(torchButton)
        layoutOverlay()
    }

    private func layoutOverlay() {
        let w = min(view.bounds.width, view.bounds.height) * 0.62
        let side = max(200, min(w, 320))
        let frame = CGRect(x: (view.bounds.width - side) / 2, y: (view.bounds.height - side) / 2 - 30, width: side, height: side)
        frameView.frame = frame
        hintLabel.frame = CGRect(x: 24, y: frame.maxY + 16, width: view.bounds.width - 48, height: 40)
        let btnW: CGFloat = 140
        let y = view.bounds.height - view.safeAreaInsets.bottom - 64
        photoButton.frame = CGRect(x: view.bounds.midX - btnW - 8, y: y, width: btnW, height: 40)
        torchButton.frame = CGRect(x: view.bounds.midX + 8, y: y, width: btnW, height: 40)
        previewLayer?.frame = view.bounds
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        layoutOverlay()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        handled = false
        requestCameraAndStart()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        stopSession()
        setTorch(false)
        navigationController?.navigationBar.setBackgroundImage(nil, for: .default)
        navigationController?.navigationBar.shadowImage = nil
        navigationController?.navigationBar.tintColor = YBTheme.signal
    }

    @objc private func close() {
        navigationController?.popViewController(animated: true)
    }

    // MARK: - 相机
    private func requestCameraAndStart() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            startSession()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    if granted { self?.startSession() } else { self?.showPermissionHint() }
                }
            }
        default:
            showPermissionHint()
        }
    }

    private func showPermissionHint() {
        let v = UIView()
        v.translatesAutoresizingMaskIntoConstraints = true
        v.frame = view.bounds
        v.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        v.backgroundColor = .black
        view.insertSubview(v, at: 0)
        let l = YBLabel("未获得相机权限\n可在系统「设置 → 音悦宝」中开启相机权限，或从相册选择二维码图片", size: 13, color: UIColor(white: 1, alpha: 0.8), lines: 0, align: .center)
        l.frame = CGRect(x: 30, y: frameView.frame.maxY + 20, width: view.bounds.width - 60, height: 80)
        l.translatesAutoresizingMaskIntoConstraints = true
        l.autoresizingMask = [.flexibleWidth]
        v.addSubview(l)
        statusView = v
        frameView.isHidden = true
        hintLabel.isHidden = true
    }

    private func startSession() {
        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            if !self.configured {
                self.session.beginConfiguration()
                self.session.sessionPreset = .high
                if let device = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: device), self.session.canAddInput(input) {
                    self.session.addInput(input)
                }
                let output = AVCaptureMetadataOutput()
                if self.session.canAddOutput(output) {
                    self.session.addOutput(output)
                    output.setMetadataObjectsDelegate(self, queue: .main)
                    if output.availableMetadataObjectTypes.contains(.qr) {
                        output.metadataObjectTypes = [.qr]
                    }
                }
                self.session.commitConfiguration()
                self.configured = true
            }
            DispatchQueue.main.async {
                if self.previewLayer == nil {
                    let layer = AVCaptureVideoPreviewLayer(session: self.session)
                    layer.videoGravity = .resizeAspectFill
                    layer.frame = self.view.bounds
                    self.view.layer.insertSublayer(layer, at: 0)
                    self.previewLayer = layer
                }
                self.frameView.isHidden = false
                self.hintLabel.isHidden = false
            }
            if !self.session.isRunning { self.session.startRunning() }
        }
    }

    private func stopSession() {
        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            if self.session.isRunning { self.session.stopRunning() }
        }
    }

    @objc private func toggleTorch() {
        setTorch(!torchOn)
    }

    private func setTorch(_ on: Bool) {
        guard let device = AVCaptureDevice.default(for: .video), device.hasTorch else {
            if on { YBToast("当前设备不支持手电筒", in: view) }
            return
        }
        do {
            try device.lockForConfiguration()
            device.torchMode = on ? .on : .off
            device.unlockForConfiguration()
            torchOn = on
            torchButton.setTitle(on ? "关闭手电筒" : "手电筒", for: .normal)
        } catch {
            torchOn = false
        }
    }

    // MARK: - 二维码识别
    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) {
        guard !handled else { return }
        for obj in metadataObjects {
            if let code = obj as? AVMetadataMachineReadableCodeObject, code.type == .qr, let s = code.stringValue, !s.isEmpty {
                handled = true
                handleCode(s)
                return
            }
        }
    }

    private func handleCode(_ code: String) {
        stopSession()
        if let id = DeepLink.opernId(from: code) {
            // 先返回上一页再查找打开
            navigationController?.popViewController(animated: false)
            guard let nav = navigationController else { return }
            let hud = YBHUD.show("正在查找曲谱…", in: nav.view)
            ApiClient.shared.findOpern(learningId: id) { [weak nav] item in
                hud.hide()
                guard let nav = nav, let root = nav.viewControllers.last else { return }
                guard let item = item else {
                    root.ybAlert("未找到曲谱", "没有找到编号为 \(id) 的曲谱，可能已下架或链接无效")
                    return
                }
                PlayerLauncher.open(item: item, from: root)
            }
            return
        }
        if let u = YBWebLink.resolve(code) {
            navigationController?.popViewController(animated: false)
            navigationController?.viewControllers.last?.ybPush(WebViewController(url: u))
            return
        }
        handled = false
        startSession()
        let a = UIAlertController(title: "无法识别的二维码", message: "请扫描音悦宝曲谱二维码（例如 t.lzjoy.com/c/opern/id/…）", preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "继续扫码", style: .cancel, handler: nil))
        present(a, animated: true, completion: nil)
    }

    // MARK: - 相册选择
    private func pickFromLibrary() {
        let picker = UIImagePickerController()
        picker.sourceType = .photoLibrary
        picker.delegate = self
        picker.allowsEditing = false
        present(picker, animated: true, completion: nil)
    }

    func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
        picker.dismiss(animated: true, completion: nil)
        guard let img = info[.originalImage] as? UIImage else { return }
        if let code = ScannerViewController.detectQRCode(in: img) {
            handleCode(code)
        } else {
            let a = UIAlertController(title: "未识别到二维码", message: "请选择包含清晰二维码的图片", preferredStyle: .alert)
            a.addAction(UIAlertAction(title: "确定", style: .default, handler: nil))
            present(a, animated: true, completion: nil)
        }
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        picker.dismiss(animated: true, completion: nil)
    }

    static func detectQRCode(in image: UIImage) -> String? {
        guard let ci = CIImage(image: image) else { return nil }
        let ctx = CIContext(options: nil)
        guard let detector = CIDetector(ofType: CIDetectorTypeQRCode, context: ctx, options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]) else { return nil }
        let features = detector.features(in: ci)
        for f in features {
            if let q = f as? CIQRCodeFeature, let s = q.messageString, !s.isEmpty { return s }
        }
        return nil
    }
}
