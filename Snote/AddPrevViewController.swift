//
//  AddPrevViewController.swift
//  Snote
//
//  Created by Andrey Kolpakov on 21.12.2017.
//  Copyright © 2017 Andrey Kolpakov. All rights reserved.
//

import UIKit

// "New note" screen opened from the Home Screen quick action (presented modally).
class AddPrevViewController: UIViewController, UIImagePickerControllerDelegate, UINavigationControllerDelegate {

    @IBOutlet weak var imageView: UIImageView!
    @IBOutlet weak var textField: UITextField!
    @IBOutlet weak var textView: UITextView!
    @IBOutlet weak var bottomConstraint: NSLayoutConstraint!
    @IBOutlet weak var itemNavBar: UINavigationItem!

    override func viewDidLoad() {
        super.viewDidLoad()
        itemNavBar.title = NSLocalizedString("New note", comment: "New note")
        textField.placeholder = NSLocalizedString("Title of this note", comment: "Title of this note")
        KeyboardFollower.observe(self, show: #selector(kbDidShow), hide: #selector(kbDidHide))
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
        imageView.image = (info[.editedImage] ?? info[.originalImage]) as? UIImage
        picker.dismiss(animated: true, completion: nil)
    }

    @IBAction func saveButton(_ sender: UIBarButtonItem) {
        if NoteStore.saveNewNote(title: textField.text, text: textView.text, image: imageView.image, from: self) {
            dismiss(animated: true, completion: nil)
        }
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
}
