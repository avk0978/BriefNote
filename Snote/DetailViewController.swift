//
//  DetailViewController.swift
//  Snote
//
//  Created by Andrey Kolpakov on 07.12.2017.
//  Copyright © 2017 Andrey Kolpakov. All rights reserved.
//

import UIKit

protocol SaveEditingDataToNotesListDelegate: AnyObject {
    func saveNote(_ note: Notes)
}

// View and edit an existing note.
class DetailViewController: UIViewController, UIImagePickerControllerDelegate, UINavigationControllerDelegate {

    weak var delegate: SaveEditingDataToNotesListDelegate?

    @IBOutlet weak var imageView: UIImageView!
    @IBOutlet weak var textField: UITextField!
    @IBOutlet weak var textView: UITextView!
    @IBOutlet weak var bottomConstraint: NSLayoutConstraint!
    private var imageLayout: NoteImageLayout!
    private var fontFollower: ChurchSlavonicFontFollower!
    var note: Notes!

    // Set when the user picks a new photo, so an unchanged photo is not re-encoded on save.
    private var imageChanged = false

    override func viewDidLoad() {
        super.viewDidLoad()
        textField.text = note.name
        textView.text = note.text
        KeyboardFollower.observe(self, show: #selector(kbDidShow), hide: #selector(kbDidHide))
        imageLayout = NoteImageLayout(imageView: imageView, textView: textView, owner: self)
        imageLayout.image = note.image.flatMap { UIImage(data: $0) }
        fontFollower = ChurchSlavonicFontFollower(textField: textField, textView: textView)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        imageLayout.update()
    }

    @objc func kbDidShow(notification: Notification) {
        bottomConstraint.constant = KeyboardFollower.bottomInset(for: notification, in: view)
    }

    @objc func kbDidHide() {
        bottomConstraint.constant = 0
    }

    func chooseImagePickerAction(source: UIImagePickerController.SourceType) {
        guard UIImagePickerController.isSourceTypeAvailable(source) else { return }
        let imagePicker = UIImagePickerController()
        imagePicker.delegate = self
        imagePicker.allowsEditing = true
        imagePicker.sourceType = source
        present(imagePicker, animated: true, completion: nil)
    }

    func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
        if let image = (info[.editedImage] ?? info[.originalImage]) as? UIImage {
            imageLayout.image = image
            imageChanged = true
        }
        picker.dismiss(animated: true, completion: nil)
    }

    @IBAction func saveButton(_ sender: UIBarButtonItem) {
        if imageChanged, let image = imageView.image {
            note.image = NoteStore.imageData(image)
        }
        note.name = textField.text
        note.text = textView.text
        delegate?.saveNote(note)
        dismiss(animated: true, completion: nil)
    }

    @IBAction func hidenKeyboard(_ sender: UIBarButtonItem) {
        view.endEditing(true)
    }

    @IBAction func photoButton(_ sender: UIBarButtonItem) {
        chooseImagePickerAction(source: .camera)
    }

    @IBAction func galleryButton(_ sender: UIBarButtonItem) {
        chooseImagePickerAction(source: .photoLibrary)
    }

    @IBAction func exitButton(_ sender: UIBarButtonItem) {
        dismiss(animated: true, completion: nil)
    }

    // Storyboard tap action; the photo's own tap is handled by NoteImageLayout.
    @IBAction func imageVCSegue(_ sender: UITapGestureRecognizer) {
    }
}
