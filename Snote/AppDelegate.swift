//
//  AppDelegate.swift
//  Snote
//
//  Created by Andrey Kolpakov on 04.12.2017.
//  Copyright © 2017 Andrey Kolpakov. All rights reserved.
//

import UIKit
import CoreData

@main
class AppDelegate: UIResponder, UIApplicationDelegate {

    var window: UIWindow?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        return true
    }

    func applicationDidEnterBackground(_ application: UIApplication) {
        saveContext()
    }

    func applicationWillTerminate(_ application: UIApplication) {
        saveContext()
    }

    // MARK: - Home Screen quick action "Add a Note"

    func application(_ application: UIApplication, performActionFor shortcutItem: UIApplicationShortcutItem, completionHandler: @escaping (Bool) -> Void) {
        guard shortcutItem.type == "AddNote", var top = window?.rootViewController else {
            completionHandler(false)
            return
        }
        // Present above whatever is on screen (for example an open note).
        while let presented = top.presentedViewController { top = presented }
        if top is AddPrevViewController {
            completionHandler(true)
            return
        }
        let storyboard = UIStoryboard(name: "Main", bundle: nil)
        let addVC = storyboard.instantiateViewController(withIdentifier: "AddPrevVC")
        top.present(addVC, animated: true) {
            completionHandler(true)
        }
    }

    // MARK: - Core Data stack

    lazy var persistentContainer: NSPersistentContainer = {
        let container = NSPersistentContainer(name: "Snote")
        container.loadPersistentStores { _, error in
            if let error = error as NSError? {
                // The notes database cannot be opened (for example the device is out of space).
                // There is nothing useful the app can show without it.
                fatalError("Unresolved error \(error), \(error.userInfo)")
            }
        }
        return container
    }()

    // MARK: - Core Data saving support

    func saveContext() {
        let context = persistentContainer.viewContext
        guard context.hasChanges else { return }
        do {
            try context.save()
        } catch {
            print("Could not save notes: \(error.localizedDescription)")
        }
    }
}

// MARK: - Shared helpers

enum NoteStore {

    // Photos are stored as JPEG: much smaller than PNG for camera pictures.
    static func imageData(_ image: UIImage) -> Data? {
        return image.jpegData(compressionQuality: 0.85)
    }

    // Saves a new note. Returns false (and shows an alert) if the note is empty or could not be saved.
    @discardableResult
    static func saveNewNote(title: String?, text: String?, image: UIImage?, from viewController: UIViewController) -> Bool {
        let title = title ?? ""
        let text = text ?? ""
        guard !title.isEmpty || !text.isEmpty else {
            showAlert(NSLocalizedString("Empty notes don't save", comment: "Empty notes don't save"), on: viewController)
            return false
        }
        guard let context = (UIApplication.shared.delegate as? AppDelegate)?.persistentContainer.viewContext else {
            return false
        }
        let note = Notes(context: context)
        note.block = false
        note.name = title
        note.text = text
        note.date = Date()
        note.image = image.flatMap { imageData($0) }
        do {
            try context.save()
            return true
        } catch {
            context.delete(note)
            showAlert(NSLocalizedString("Could not save the note", comment: "Save error"), on: viewController)
            return false
        }
    }

    static func showAlert(_ message: String, on viewController: UIViewController) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: NSLocalizedString("OK", comment: "OK"), style: .cancel, handler: nil))
        viewController.present(alert, animated: true, completion: nil)
    }
}

// Moves the bottom of a note editor above the keyboard.
enum KeyboardFollower {

    static func observe(_ observer: Any, show: Selector, hide: Selector) {
        NotificationCenter.default.addObserver(observer, selector: show, name: UIResponder.keyboardWillShowNotification, object: nil)
        NotificationCenter.default.addObserver(observer, selector: hide, name: UIResponder.keyboardWillHideNotification, object: nil)
    }

    // Keyboard height minus the bottom safe area (the constraint is attached to the safe area).
    static func bottomInset(for notification: Notification, in view: UIView) -> CGFloat {
        guard let frame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return 0 }
        let keyboardInView = view.convert(frame, from: nil)
        let overlap = view.bounds.maxY - keyboardInView.minY
        return max(0, overlap - view.safeAreaInsets.bottom)
    }
}
