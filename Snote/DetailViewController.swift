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
        imageLayout.image = NoteStore.photo(from: note.image)
        fontFollower = ChurchSlavonicFontFollower(textField: textField, textView: textView)
        addChurchSlavonicButtonIfNeeded()
    }

    // MARK: - Old Church Slavonic text (UCS) → Unicode

    // "Тт" appears only for notes typed in the old UCS font encoding, or already converted ones.
    private func addChurchSlavonicButtonIfNeeded() {
        let isUCS = UCSConverter.looksLikeUCS(textView.text) || UCSConverter.looksLikeUCS(textField.text, minMatches: 1)
        guard isUCS || UCSOriginals.original(of: note) != nil,
              let toolbar = view.firstSubview(of: UIToolbar.self), var items = toolbar.items else { return }
        let button = UIBarButtonItem(title: "Тт", style: .plain, target: self, action: #selector(churchSlavonicMenu(_:)))
        button.accessibilityLabel = NSLocalizedString("Church Slavonic text", comment: "UCS menu title")
        let position = min(3, items.count)   // after the keyboard button
        items.insert(contentsOf: [UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil), button], at: position)
        toolbar.setItems(items, animated: false)
    }

    @objc private func churchSlavonicMenu(_ sender: UIBarButtonItem) {
        let sheet = UIAlertController(title: NSLocalizedString("Church Slavonic text", comment: "UCS menu title"),
                                      message: NSLocalizedString("UCS explanation", comment: "UCS menu message"),
                                      preferredStyle: .actionSheet)
        if UCSConverter.looksLikeUCS(textView.text) || UCSConverter.looksLikeUCS(textField.text, minMatches: 1) {
            sheet.addAction(UIAlertAction(title: NSLocalizedString("Convert to Unicode", comment: "UCS convert"), style: .default) { [weak self] _ in
                self?.convertFromUCS()
            })
        }
        if let original = UCSOriginals.original(of: note) {
            sheet.addAction(UIAlertAction(title: NSLocalizedString("Restore the original text", comment: "UCS restore"), style: .default) { [weak self] _ in
                guard let self = self else { return }
                self.textField.text = original.name
                self.textView.text = original.text
                self.fontFollower.update()
                self.saveTextNow()
            })
        }
        sheet.addAction(UIAlertAction(title: NSLocalizedString("Cancel", comment: "Cancel"), style: .cancel))
        sheet.popoverPresentationController?.barButtonItem = sender
        present(sheet, animated: true)
    }

    private func convertFromUCS() {
        // Keep the text as it is stored now; without a saved original nothing is converted.
        guard UCSOriginals.keep(name: note.name, text: note.text, of: note) else {
            NoteStore.showAlert(NSLocalizedString("Could not save the original text", comment: "UCS keep error"), on: self)
            return
        }
        // In 3.5 the title was typed in the same UCS font as the text: a UCS text converts its title too.
        let bodyIsUCS = UCSConverter.looksLikeUCS(textView.text)
        if bodyIsUCS || UCSConverter.looksLikeUCS(textField.text, minMatches: 1) {
            textField.text = UCSConverter.toUnicode(textField.text ?? "")
        }
        if bodyIsUCS { textView.text = UCSConverter.toUnicode(textView.text) }
        fontFollower.update()
        imageLayout.update()
        saveTextNow()
    }

    // Converting / restoring is saved at once (the photo is saved by "+" as before).
    private func saveTextNow() {
        note.name = textField.text
        note.text = textView.text
        delegate?.saveNote(note)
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
