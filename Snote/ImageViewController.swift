//
//  ImageViewController.swift
//  Snote
//
//  Created by Andrey Kolpakov on 07.12.2017.
//  Copyright © 2017 Andrey Kolpakov. All rights reserved.
//

import UIKit

// Full-screen photo of a note: pinch or double-tap to zoom, save to Photos, share, close.
class ImageViewController: UIViewController, UIScrollViewDelegate {

    // Storyboard outlet; the photo is shown in a zoomable scroll view built in code instead.
    @IBOutlet weak var imageView: UIImageView!
    var image: UIImage?

    private let scrollView = UIScrollView()
    private let photoView = UIImageView()

    override var prefersStatusBarHidden: Bool { return true }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        imageView?.removeFromSuperview()
        view.gestureRecognizers?.forEach { view.removeGestureRecognizer($0) }

        scrollView.frame = view.bounds
        scrollView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        scrollView.delegate = self
        scrollView.minimumZoomScale = 1
        scrollView.maximumZoomScale = 5
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.contentInsetAdjustmentBehavior = .never
        view.addSubview(scrollView)

        photoView.image = image
        photoView.contentMode = .scaleAspectFit
        photoView.frame = scrollView.bounds
        photoView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        photoView.isUserInteractionEnabled = true
        scrollView.addSubview(photoView)

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(toggleZoom(_:)))
        doubleTap.numberOfTapsRequired = 2
        scrollView.addGestureRecognizer(doubleTap)

        let close = makeButton("xmark", label: NSLocalizedString("Close", comment: "Close the photo"), action: #selector(closeTapped))
        let save = makeButton("square.and.arrow.down", label: NSLocalizedString("Save to Photos", comment: "Save the photo"), action: #selector(saveTapped))
        let share = makeButton("square.and.arrow.up", label: NSLocalizedString("Share", comment: "Share the photo"), action: #selector(shareTapped(_:)))
        let actions = UIStackView(arrangedSubviews: [save, share])
        actions.spacing = 16
        actions.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(close)
        view.addSubview(actions)
        let guide = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            close.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 16),
            close.topAnchor.constraint(equalTo: guide.topAnchor, constant: 12),
            actions.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -16),
            actions.topAnchor.constraint(equalTo: guide.topAnchor, constant: 12),
        ])
    }

    private func makeButton(_ symbol: String, label: String, action: Selector) -> UIButton {
        let button = UIButton(type: .system)
        let config = UIImage.SymbolConfiguration(pointSize: 18, weight: .semibold)
        button.setImage(UIImage(systemName: symbol, withConfiguration: config), for: .normal)
        button.tintColor = .white
        button.backgroundColor = UIColor(white: 0, alpha: 0.5)
        button.layer.cornerRadius = 22
        button.accessibilityLabel = label
        button.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            button.widthAnchor.constraint(equalToConstant: 44),
            button.heightAnchor.constraint(equalToConstant: 44),
        ])
        button.addTarget(self, action: action, for: .touchUpInside)
        return button
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        return photoView
    }

    @objc private func toggleZoom(_ gesture: UITapGestureRecognizer) {
        if scrollView.zoomScale > 1 {
            scrollView.setZoomScale(1, animated: true)
        } else {
            let point = gesture.location(in: photoView)
            let size = CGSize(width: scrollView.bounds.width / 2.5, height: scrollView.bounds.height / 2.5)
            scrollView.zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2,
                                       width: size.width, height: size.height), animated: true)
        }
    }

    @objc private func closeTapped() {
        dismiss(animated: true, completion: nil)
    }

    @objc private func saveTapped() {
        guard let image = image else { return }
        UIImageWriteToSavedPhotosAlbum(image, self, #selector(photoSaved(_:didFinishSavingWithError:contextInfo:)), nil)
    }

    @objc private func photoSaved(_ image: UIImage, didFinishSavingWithError error: Error?, contextInfo: UnsafeRawPointer) {
        let message = error == nil
            ? NSLocalizedString("Saved to Photos", comment: "Photo saved")
            : NSLocalizedString("Could not save the photo", comment: "Photo save error")
        NoteStore.showAlert(message, on: self)
    }

    @objc private func shareTapped(_ sender: UIButton) {
        guard let image = image else { return }
        let activity = UIActivityViewController(activityItems: [image], applicationActivities: nil)
        activity.popoverPresentationController?.sourceView = sender
        present(activity, animated: true, completion: nil)
    }

    // Storyboard tap action (kept so the storyboard connection stays valid); not used.
    @IBAction func exitImageVC(_ sender: UITapGestureRecognizer) {
    }
}
