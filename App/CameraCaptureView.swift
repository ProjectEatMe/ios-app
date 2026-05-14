@preconcurrency import AVFoundation
import SwiftUI
import UIKit

struct CameraCaptureView: UIViewControllerRepresentable {
    let onComplete: (UIImage?) -> Void
    let onBarcodeTapped: (() -> Void)?

    init(onComplete: @escaping (UIImage?) -> Void, onBarcodeTapped: (() -> Void)? = nil) {
        self.onComplete = onComplete
        self.onBarcodeTapped = onBarcodeTapped
    }

    func makeUIViewController(context: Context) -> CameraCaptureViewController {
        let viewController = CameraCaptureViewController()
        viewController.onComplete = onComplete
        viewController.onBarcodeTapped = onBarcodeTapped
        return viewController
    }

    func updateUIViewController(_ uiViewController: CameraCaptureViewController, context: Context) {}
}

struct PhotoLibraryCaptureView: UIViewControllerRepresentable {
    let onComplete: (UIImage?) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onComplete: onComplete)
    }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.delegate = context.coordinator
        picker.sourceType = .photoLibrary
        picker.allowsEditing = false
        picker.mediaTypes = ["public.image"]
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        private let onComplete: (UIImage?) -> Void

        init(onComplete: @escaping (UIImage?) -> Void) {
            self.onComplete = onComplete
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onComplete(nil)
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            let image = (info[.editedImage] as? UIImage) ?? (info[.originalImage] as? UIImage)
            onComplete(image)
        }
    }
}

final class CameraCaptureViewController: UIViewController, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
    var onComplete: ((UIImage?) -> Void)?
    var onBarcodeTapped: (() -> Void)?

    private let session = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
    private let sessionQueue = DispatchQueue(label: "com.carterdessommes.eatme.camera-session")

    private let previewView = CameraPreviewView()
    private let messageLabel = UILabel()
    private let closeButton = UIButton(type: .system)
    private let photoLibraryButton = UIButton(type: .system)
    private let barcodeButton = UIButton(type: .system)
    private let shutterButton = UIButton(type: .system)

    private var activePhotoCaptureProcessor: PhotoCaptureProcessor?
    private var hasConfiguredSession = false
    private var isConfiguringSession = false
    private var isCapturingPhoto = false
    private var isViewVisible = false

    override func viewDidLoad() {
        super.viewDidLoad()
        configureViewHierarchy()
        handleCameraAuthorization()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        isViewVisible = true
        startSessionIfNeeded()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        isViewVisible = false
        stopSession()
    }

    private func configureViewHierarchy() {
        view.backgroundColor = .black

        previewView.translatesAutoresizingMaskIntoConstraints = false
        previewView.previewLayer.videoGravity = .resizeAspectFill
        view.addSubview(previewView)

        closeButton.translatesAutoresizingMaskIntoConstraints = false
        closeButton.setTitle("Cancel", for: .normal)
        closeButton.setTitleColor(.white, for: .normal)
        closeButton.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        closeButton.backgroundColor = UIColor.black.withAlphaComponent(0.28)
        closeButton.layer.cornerRadius = 18
        closeButton.contentEdgeInsets = UIEdgeInsets(top: 10, left: 14, bottom: 10, right: 14)
        closeButton.addTarget(self, action: #selector(cancelTapped), for: .touchUpInside)
        view.addSubview(closeButton)

        photoLibraryButton.translatesAutoresizingMaskIntoConstraints = false
        photoLibraryButton.setImage(UIImage(systemName: "photo.on.rectangle"), for: .normal)
        photoLibraryButton.tintColor = .white
        photoLibraryButton.backgroundColor = UIColor.black.withAlphaComponent(0.28)
        photoLibraryButton.layer.cornerRadius = 28
        photoLibraryButton.addTarget(self, action: #selector(photoLibraryTapped), for: .touchUpInside)
        photoLibraryButton.accessibilityLabel = "Choose from photo library"
        photoLibraryButton.isHidden = !UIImagePickerController.isSourceTypeAvailable(.photoLibrary)
        view.addSubview(photoLibraryButton)

        barcodeButton.translatesAutoresizingMaskIntoConstraints = false
        barcodeButton.setImage(UIImage(systemName: "barcode.viewfinder"), for: .normal)
        barcodeButton.tintColor = .white
        barcodeButton.backgroundColor = UIColor.black.withAlphaComponent(0.28)
        barcodeButton.layer.cornerRadius = 28
        barcodeButton.addTarget(self, action: #selector(barcodeTapped), for: .touchUpInside)
        barcodeButton.accessibilityLabel = "Scan barcode"
        barcodeButton.isHidden = onBarcodeTapped == nil
        view.addSubview(barcodeButton)

        shutterButton.translatesAutoresizingMaskIntoConstraints = false
        shutterButton.backgroundColor = .white
        shutterButton.layer.cornerRadius = 34
        shutterButton.layer.borderWidth = 6
        shutterButton.layer.borderColor = UIColor.white.withAlphaComponent(0.35).cgColor
        shutterButton.addTarget(self, action: #selector(captureTapped), for: .touchUpInside)
        view.addSubview(shutterButton)

        messageLabel.translatesAutoresizingMaskIntoConstraints = false
        messageLabel.textColor = .white
        messageLabel.font = .systemFont(ofSize: 16, weight: .medium)
        messageLabel.textAlignment = .center
        messageLabel.numberOfLines = 0
        messageLabel.backgroundColor = UIColor.black.withAlphaComponent(0.42)
        messageLabel.layer.cornerRadius = 20
        messageLabel.layer.masksToBounds = true
        messageLabel.isHidden = true
        view.addSubview(messageLabel)

        NSLayoutConstraint.activate([
            previewView.topAnchor.constraint(equalTo: view.topAnchor),
            previewView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            previewView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            previewView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            closeButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            closeButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),

            photoLibraryButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            photoLibraryButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -30),
            photoLibraryButton.widthAnchor.constraint(equalToConstant: 56),
            photoLibraryButton.heightAnchor.constraint(equalToConstant: 56),

            barcodeButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            barcodeButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -30),
            barcodeButton.widthAnchor.constraint(equalToConstant: 56),
            barcodeButton.heightAnchor.constraint(equalToConstant: 56),

            shutterButton.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            shutterButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -24),
            shutterButton.widthAnchor.constraint(equalToConstant: 68),
            shutterButton.heightAnchor.constraint(equalToConstant: 68),

            messageLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            messageLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            messageLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    private func handleCameraAuthorization() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureSessionIfNeeded()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    guard let self else {
                        return
                    }

                    if granted {
                        self.configureSessionIfNeeded()
                    } else {
                        self.showMessage("Camera access is required to take a picture.")
                    }
                }
            }
        case .denied, .restricted:
            showMessage("Camera access is unavailable. Enable it in Settings to take a picture.")
        @unknown default:
            showMessage("Camera access is unavailable.")
        }
    }

    private func configureSessionIfNeeded() {
        if hasConfiguredSession {
            startSessionIfNeeded()
            return
        }

        guard !isConfiguringSession else {
            return
        }

        isConfiguringSession = true
        shutterButton.isEnabled = false

        let captureSession = session
        let photoOutput = photoOutput

        sessionQueue.async { [weak self, captureSession, photoOutput] in
            guard let self else {
                return
            }

            let configurationError: String? = {
                captureSession.beginConfiguration()
                defer {
                    captureSession.commitConfiguration()
                }

                captureSession.sessionPreset = .photo

                guard
                    let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                    let input = try? AVCaptureDeviceInput(device: device),
                    captureSession.canAddInput(input)
                else {
                    return "The back camera could not be configured."
                }

                captureSession.addInput(input)

                guard captureSession.canAddOutput(photoOutput) else {
                    return "Photo capture output could not be configured."
                }

                captureSession.addOutput(photoOutput)
                photoOutput.isHighResolutionCaptureEnabled = true
                return nil
            }()

            DispatchQueue.main.async {
                self.isConfiguringSession = false

                if let configurationError {
                    self.hasConfiguredSession = false
                    self.showMessage(configurationError)
                    return
                }

                self.hasConfiguredSession = true
                self.previewView.previewLayer.session = captureSession
                self.shutterButton.isEnabled = true

                if self.isViewVisible {
                    self.startSessionIfNeeded()
                }
            }
        }
    }

    private func startSessionIfNeeded() {
        guard hasConfiguredSession else {
            return
        }

        let captureSession = session

        sessionQueue.async { [captureSession] in
            guard !captureSession.isRunning else {
                return
            }

            captureSession.startRunning()
        }
    }

    private func stopSession() {
        let captureSession = session

        sessionQueue.async { [captureSession] in
            guard captureSession.isRunning else {
                return
            }

            captureSession.stopRunning()
        }
    }

    private func showMessage(_ message: String) {
        messageLabel.text = message
        messageLabel.isHidden = false
        shutterButton.isHidden = true
    }

    @objc
    private func cancelTapped() {
        onComplete?(nil)
    }

    @objc
    private func captureTapped() {
        guard !isCapturingPhoto else {
            return
        }

        isCapturingPhoto = true
        shutterButton.isEnabled = false

        let settings = AVCapturePhotoSettings()
        settings.isHighResolutionPhotoEnabled = true
        let processor = PhotoCaptureProcessor { [weak self] image in
            Task { @MainActor in
                guard let self else {
                    return
                }

                self.isCapturingPhoto = false
                self.shutterButton.isEnabled = true
                self.activePhotoCaptureProcessor = nil
                self.onComplete?(image)
            }
        }

        activePhotoCaptureProcessor = processor
        photoOutput.capturePhoto(with: settings, delegate: processor)
    }

    @objc
    private func photoLibraryTapped() {
        guard UIImagePickerController.isSourceTypeAvailable(.photoLibrary) else {
            return
        }

        let picker = UIImagePickerController()
        picker.delegate = self
        picker.sourceType = .photoLibrary
        picker.allowsEditing = false
        picker.mediaTypes = ["public.image"]
        present(picker, animated: true)
    }

    @objc
    private func barcodeTapped() {
        onBarcodeTapped?()
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        picker.dismiss(animated: true)
    }

    func imagePickerController(
        _ picker: UIImagePickerController,
        didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
    ) {
        let image = (info[.editedImage] as? UIImage) ?? (info[.originalImage] as? UIImage)

        picker.dismiss(animated: true) { [weak self] in
            self?.onComplete?(image)
        }
    }
}

private final class PhotoCaptureProcessor: NSObject, AVCapturePhotoCaptureDelegate {
    private let onImageCaptured: (UIImage?) -> Void

    init(onImageCaptured: @escaping (UIImage?) -> Void) {
        self.onImageCaptured = onImageCaptured
    }

    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: Error?
    ) {
        let image: UIImage?

        if let error {
            print("Camera capture failed: \(error.localizedDescription)")
            image = nil
        } else if let data = photo.fileDataRepresentation() {
            image = UIImage(data: data)
        } else {
            image = nil
        }

        onImageCaptured(image)
    }
}

private final class CameraPreviewView: UIView {
    override class var layerClass: AnyClass {
        AVCaptureVideoPreviewLayer.self
    }

    var previewLayer: AVCaptureVideoPreviewLayer {
        guard let previewLayer = layer as? AVCaptureVideoPreviewLayer else {
            fatalError("Expected AVCaptureVideoPreviewLayer")
        }

        return previewLayer
    }
}
