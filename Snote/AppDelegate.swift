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

    // The window lives in SceneDelegate: iOS 27 refuses to launch an app built with
    // the current SDK that does not adopt the UIScene life cycle.

    func application(_ application: UIApplication, willFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        #if DEBUG
        DemoContent.seedIfRequested(into: persistentContainer.viewContext)
        #endif
        return true
    }

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        return true
    }

    func applicationWillTerminate(_ application: UIApplication) {
        saveContext()
    }

    // MARK: - Home Screen quick action "Add a Note"

    /// Shows the "add note" screen above whatever is on screen (for example an open note).
    static func handle(_ shortcutItem: UIApplicationShortcutItem, in window: UIWindow?, completion: @escaping (Bool) -> Void) {
        guard shortcutItem.type == "AddNote", var top = window?.rootViewController else {
            completion(false)
            return
        }
        while let presented = top.presentedViewController { top = presented }
        if top is AddPrevViewController {
            completion(true)
            return
        }
        let storyboard = UIStoryboard(name: "Main", bundle: nil)
        let addVC = storyboard.instantiateViewController(withIdentifier: "AddPrevVC")
        top.present(addVC, animated: true) {
            completion(true)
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

// MARK: - Scene (the window; Main.storyboard is loaded through the scene manifest in Info.plist)

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        // Cold start from the Home Screen quick action: present once the storyboard UI is on screen.
        if let item = connectionOptions.shortcutItem {
            DispatchQueue.main.async { [weak self] in
                AppDelegate.handle(item, in: self?.window) { _ in }
            }
        }
    }

    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem, completionHandler: @escaping (Bool) -> Void) {
        AppDelegate.handle(shortcutItem, in: window, completion: completionHandler)
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        (UIApplication.shared.delegate as? AppDelegate)?.saveContext()
    }
}

// MARK: - Shared helpers

enum NoteStore {

    // Photos are stored as JPEG: much smaller than PNG for camera pictures.
    static func imageData(_ image: UIImage) -> Data? {
        return image.jpegData(compressionQuality: 0.85)
    }

    /// The note's photo, or nil if there is none. Versions up to 3.5 saved the grey camera
    /// placeholder ("Photo" asset) as the image of every note without a photo; it is not shown.
    /// The stored data is left untouched.
    static func photo(from data: Data?) -> UIImage? {
        guard let data = data, let image = UIImage(data: data) else { return nil }
        return isLegacyPlaceholder(image) ? nil : image
    }

    private static func isLegacyPlaceholder(_ image: UIImage) -> Bool {
        guard let cg = image.cgImage, cg.width == cg.height, [95, 190, 285].contains(cg.width) else { return false }
        let scale = CGFloat(cg.width) / 95
        guard let asset = UIImage(named: "Photo", in: nil, compatibleWith: UITraitCollection(displayScale: scale))?.cgImage,
              let a = thumbnailPixels(cg), let b = thumbnailPixels(asset) else { return false }
        var diff = 0
        for i in 0..<a.count { diff += abs(Int(a[i]) - Int(b[i])) }
        return diff / a.count < 8   // average difference per channel, out of 255
    }

    private static func thumbnailPixels(_ image: CGImage) -> [UInt8]? {
        let side = 16
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn: Bool = pixels.withUnsafeMutableBytes { buffer in
            guard let ctx = CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                      bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.interpolationQuality = .medium
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        return drawn ? pixels : nil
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

// Note editor photo: a thumbnail in the top-right corner of the text (about 15% of the screen),
// the text flows around it. No photo: the text uses the whole area. Tap opens the full-screen viewer.
final class NoteImageLayout: NSObject {

    private let imageView: UIImageView
    private weak var textView: UITextView?
    private weak var owner: UIViewController?

    init(imageView: UIImageView, textView: UITextView, owner: UIViewController) {
        self.imageView = imageView
        self.textView = textView
        self.owner = owner
        super.init()
        // Take the photo out of the storyboard stack: the text area then fills the screen.
        imageView.removeFromSuperview()
        imageView.removeConstraints(imageView.constraints)
        imageView.gestureRecognizers?.forEach { imageView.removeGestureRecognizer($0) }
        imageView.translatesAutoresizingMaskIntoConstraints = true
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.layer.cornerRadius = 8
        imageView.isUserInteractionEnabled = true
        imageView.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(openFullScreen)))
        textView.addSubview(imageView)
        update()
    }

    var image: UIImage? {
        get { return imageView.image }
        set { imageView.image = newValue; update() }
    }

    // Call from viewDidLayoutSubviews (sizes are known only after layout).
    func update() {
        guard let textView = textView else { return }
        guard let image = imageView.image, image.size.width > 0, image.size.height > 0,
              textView.bounds.width > 0 else {
            imageView.isHidden = true
            if !textView.textContainer.exclusionPaths.isEmpty { textView.textContainer.exclusionPaths = [] }
            return
        }
        let screen = owner?.view.bounds.size ?? UIScreen.main.bounds.size
        let ratio = image.size.width / image.size.height
        var width = (screen.width * screen.height * 0.15 * ratio).squareRoot()
        var height = width / ratio
        let maxWidth = textView.bounds.width * 0.55
        let maxHeight = screen.height * 0.35
        if width > maxWidth { width = maxWidth; height = width / ratio }
        if height > maxHeight { height = maxHeight; width = height * ratio }

        let inset = textView.textContainerInset
        // Top-left corner.
        let frame = CGRect(x: inset.left, y: inset.top, width: width, height: height)
        imageView.frame = frame
        imageView.isHidden = false
        // Exclusion paths are in text-container coordinates (offset by the container inset).
        let gap: CGFloat = 8
        let excluded = CGRect(x: 0, y: 0, width: width + gap, height: height + gap / 2)
        // UIBezierPath compares by identity, so compare the rectangle to avoid needless re-layout.
        if textView.textContainer.exclusionPaths.first?.bounds != excluded || textView.textContainer.exclusionPaths.count != 1 {
            textView.textContainer.exclusionPaths = [UIBezierPath(rect: excluded)]
        }
    }

    @objc private func openFullScreen() {
        guard let image = imageView.image, let owner = owner else { return }
        let storyboard = owner.storyboard ?? UIStoryboard(name: "Main", bundle: nil)
        guard let vc = storyboard.instantiateViewController(withIdentifier: "ImageVC") as? ImageViewController else { return }
        vc.image = image
        vc.modalPresentationStyle = .fullScreen
        owner.view.endEditing(true)
        owner.present(vc, animated: true, completion: nil)
    }
}

// Church Slavonic text (typed with the SLKey keyboard) is shown in the Ponomar Unicode font.
enum ChurchSlavonic {

    static let fontName = "Ponomar-Regular"

    // Historic Cyrillic letters and combining marks that ordinary Russian/Ukrainian text never uses.
    static func contains(_ text: String?) -> Bool {
        guard let text = text else { return false }
        return text.unicodeScalars.contains { scalar in
            let v = scalar.value
            return (0x0460...0x0489).contains(v) || (0xA640...0xA69F).contains(v)
                || (0x1C80...0x1C8F).contains(v) || (0x2DE0...0x2DFF).contains(v)
        }
    }

    static func font(for text: String?, base: UIFont) -> UIFont {
        guard contains(text), let font = UIFont(name: fontName, size: base.pointSize) else { return base }
        return font
    }
}

// Applies the Church Slavonic font to a note editor's title and text as the user types.
final class ChurchSlavonicFontFollower: NSObject {

    private weak var textField: UITextField?
    private weak var textView: UITextView?
    private let fieldFont: UIFont
    private let viewFont: UIFont

    init(textField: UITextField, textView: UITextView) {
        self.textField = textField
        self.textView = textView
        fieldFont = textField.font ?? UIFont.boldSystemFont(ofSize: 20)
        viewFont = textView.font ?? UIFont.systemFont(ofSize: 20)
        super.init()
        textField.addTarget(self, action: #selector(update), for: .editingChanged)
        NotificationCenter.default.addObserver(self, selector: #selector(update), name: UITextView.textDidChangeNotification, object: textView)
        // Title: away from the screen edge, and tall enough for Ponomar's marks above the letters.
        textField.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 16, height: 1))
        textField.leftViewMode = .always
        textField.rightView = UIView(frame: CGRect(x: 0, y: 0, width: 16, height: 1))
        textField.rightViewMode = .always
        textField.constraints.filter { $0.firstAttribute == .height && $0.secondItem == nil }.forEach { $0.constant = max($0.constant, 40) }
        // Body text starts at the same 16 pt (5 pt of it is the container's line padding).
        var inset = textView.textContainerInset
        inset.left = 11
        inset.right = 11
        textView.textContainerInset = inset
        update()
    }

    @objc func update() {
        if let field = textField {
            // A Church Slavonic note gets a Church Slavonic title too.
            let font = ChurchSlavonic.font(for: (field.text ?? "") + (textView?.text ?? ""), base: fieldFont)
            if field.font != font { field.font = font }
        }
        if let view = textView {
            let font = ChurchSlavonic.font(for: view.text, base: viewFont)
            if view.font != font { view.font = font }
        }
    }
}

#if DEBUG
// MARK: - Demo content for App Store screenshots (Debug builds only)
//
// Launch arguments:  -demoSeed            replace all notes with sample notes in the current language
//                    -demoScreen <name>   list | detail | search | add
enum DemoContent {

    private struct Sample {
        let title: String
        let text: String
        let minutesAgo: Double
        let blocked: Bool
        let picture: Int   // 0 = no picture, 1 = mountains, 2 = sunset at sea
    }

    static var screen: String? { UserDefaults.standard.string(forKey: "demoScreen") }
    private static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-demoSeed") }
    private static var shown = false

    private static var language: String {
        let code = String((Locale.preferredLanguages.first ?? "en").prefix(2))
        return ["ru", "uk"].contains(code) ? code : "en"
    }

    static var searchQuery: String { language == "en" ? "sea" : "мор" }

    private static var samples: [Sample] {
        switch language {
        case "ru":
            return [
                Sample(title: "Список покупок", text: "Молоко, хлеб, яйца, яблоки, кофе в зёрнах, оливковое масло", minutesAgo: 12, blocked: false, picture: 0),
                Sample(title: "Поездка в горы", text: "Проверить машину, взять тёплые куртки, зарядку и термос. Выезд в 7:00.", minutesAgo: 95, blocked: false, picture: 1),
                Sample(title: "Идеи на выходные", text: "Прогуляться по старому городу, зайти в новое кафе у парка, позвонить родителям.", minutesAgo: 300, blocked: false, picture: 0),
                Sample(title: "Wi‑Fi на даче", text: "Сеть Dacha_5G. Пароль — на наклейке роутера.", minutesAgo: 1500, blocked: true, picture: 0),
                Sample(title: "Прочитать", text: "«Старик и море» — Эрнест Хемингуэй", minutesAgo: 2900, blocked: false, picture: 0),
                Sample(title: "Закат у моря", text: "Лучшее место — пирс в конце пляжа, около 19:30.", minutesAgo: 4400, blocked: false, picture: 2),
                Sample(title: "Врач", text: "Вторник, 10:30, кабинет 214. Взять результаты анализов.", minutesAgo: 7300, blocked: false, picture: 0)
            ]
        case "uk":
            return [
                Sample(title: "Список покупок", text: "Молоко, хліб, яйця, яблука, кава в зернах, оливкова олія", minutesAgo: 12, blocked: false, picture: 0),
                Sample(title: "Поїздка в гори", text: "Перевірити авто, взяти теплі куртки, зарядку й термос. Виїзд о 7:00.", minutesAgo: 95, blocked: false, picture: 1),
                Sample(title: "Ідеї на вихідні", text: "Прогулятися старим містом, зайти в нову кав’ярню біля парку, зателефонувати батькам.", minutesAgo: 300, blocked: false, picture: 0),
                Sample(title: "Wi‑Fi на дачі", text: "Мережа Dacha_5G. Пароль — на наліпці роутера.", minutesAgo: 1500, blocked: true, picture: 0),
                Sample(title: "Прочитати", text: "«Старий і море» — Ернест Гемінґвей", minutesAgo: 2900, blocked: false, picture: 0),
                Sample(title: "Захід сонця біля моря", text: "Найкраще місце — пірс наприкінці пляжу, близько 19:30.", minutesAgo: 4400, blocked: false, picture: 2),
                Sample(title: "Лікар", text: "Вівторок, 10:30, кабінет 214. Взяти результати аналізів.", minutesAgo: 7300, blocked: false, picture: 0)
            ]
        default:
            return [
                Sample(title: "Shopping list", text: "Milk, bread, eggs, apples, coffee beans, olive oil", minutesAgo: 12, blocked: false, picture: 0),
                Sample(title: "Trip to the mountains", text: "Check the car, take warm jackets, a charger and a thermos. Leave at 7:00.", minutesAgo: 95, blocked: false, picture: 1),
                Sample(title: "Weekend ideas", text: "Walk around the old town, try the new café by the park, call my parents.", minutesAgo: 300, blocked: false, picture: 0),
                Sample(title: "Wi‑Fi at the cottage", text: "Network Dacha_5G. The password is on the router sticker.", minutesAgo: 1500, blocked: true, picture: 0),
                Sample(title: "To read", text: "“The Old Man and the Sea” by Ernest Hemingway", minutesAgo: 2900, blocked: false, picture: 0),
                Sample(title: "Sunset at the sea", text: "Best spot: the pier at the end of the beach, around 7:30 pm.", minutesAgo: 4400, blocked: false, picture: 2),
                Sample(title: "Doctor", text: "Tuesday 10:30, room 214. Bring the test results.", minutesAgo: 7300, blocked: false, picture: 0)
            ]
        }
    }

    static var detailTitle: String { samples[1].title }

    static var newNote: (title: String, text: String) {
        switch language {
        case "ru": return ("Сантехник", "На кухне капает кран. Спросить про пятницу после 18:00.")
        case "uk": return ("Сантехнік", "На кухні капає кран. Запитати про п’ятницю після 18:00.")
        default:   return ("Plumber", "The kitchen tap is dripping. Ask about Friday after 6 pm.")
        }
    }

    static func seedIfRequested(into context: NSManagedObjectContext) {
        guard isRequested else { return }
        let request: NSFetchRequest<Notes> = Notes.fetchRequest()
        (try? context.fetch(request))?.forEach { context.delete($0) }
        for sample in samples {
            let note = Notes(context: context)
            note.name = sample.title
            note.text = sample.text
            note.block = sample.blocked
            note.date = Date(timeIntervalSinceNow: -sample.minutesAgo * 60)
            note.image = picture(sample.picture).flatMap { NoteStore.imageData($0) }
        }
        try? context.save()
    }

    // Opens the requested screen once, after the notes list has appeared.
    static func showScreenIfRequested(from list: MainTableViewController) {
        guard isRequested, !shown, let screen = screen else { return }
        shown = true
        switch screen {
        case "detail":
            if let row = list.notesArray.firstIndex(where: { $0.name == detailTitle }) {
                let indexPath = IndexPath(row: row, section: 0)
                list.tableView.selectRow(at: indexPath, animated: false, scrollPosition: .none)
                list.performSegue(withIdentifier: "detailSegue", sender: nil)
            }
        case "search":
            list.searchController.isActive = true
            list.searchController.searchBar.text = searchQuery
            list.updateSearchResults(for: list.searchController)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                list.searchController.searchBar.resignFirstResponder()
            }
        case "add":
            let storyboard = UIStoryboard(name: "Main", bundle: nil)
            if let addVC = storyboard.instantiateViewController(withIdentifier: "AddVC") as? AddViewController {
                addVC.loadViewIfNeeded()
                addVC.textField.text = newNote.title
                addVC.textView.text = newNote.text
                list.navigationController?.pushViewController(addVC, animated: false)
            }
        default:
            break
        }
    }

    // Simple drawn pictures, so the screenshots need no photo files.
    private static func picture(_ kind: Int) -> UIImage? {
        guard kind != 0 else { return nil }
        let size = CGSize(width: 900, height: 600)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let cg = ctx.cgContext
            let space = CGColorSpaceCreateDeviceRGB()
            let top = kind == 1 ? UIColor(red: 0.36, green: 0.62, blue: 0.93, alpha: 1) : UIColor(red: 0.98, green: 0.55, blue: 0.33, alpha: 1)
            let bottom = kind == 1 ? UIColor(red: 0.80, green: 0.91, blue: 0.99, alpha: 1) : UIColor(red: 0.99, green: 0.84, blue: 0.55, alpha: 1)
            if let gradient = CGGradient(colorsSpace: space, colors: [top.cgColor, bottom.cgColor] as CFArray, locations: [0, 1]) {
                cg.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
            }
            if kind == 1 {
                UIColor(white: 1, alpha: 0.9).setFill()
                cg.fillEllipse(in: CGRect(x: 650, y: 80, width: 110, height: 110))
                let far = UIBezierPath()
                far.move(to: CGPoint(x: 0, y: 460)); far.addLine(to: CGPoint(x: 230, y: 210)); far.addLine(to: CGPoint(x: 420, y: 400))
                far.addLine(to: CGPoint(x: 600, y: 180)); far.addLine(to: CGPoint(x: 900, y: 470)); far.addLine(to: CGPoint(x: 900, y: 600)); far.addLine(to: CGPoint(x: 0, y: 600)); far.close()
                UIColor(red: 0.42, green: 0.50, blue: 0.62, alpha: 1).setFill(); far.fill()
                let snow = UIBezierPath()
                snow.move(to: CGPoint(x: 600, y: 180)); snow.addLine(to: CGPoint(x: 655, y: 233)); snow.addLine(to: CGPoint(x: 545, y: 245)); snow.close()
                UIColor.white.setFill(); snow.fill()
                let near = UIBezierPath()
                near.move(to: CGPoint(x: 0, y: 520)); near.addQuadCurve(to: CGPoint(x: 900, y: 500), controlPoint: CGPoint(x: 450, y: 380))
                near.addLine(to: CGPoint(x: 900, y: 600)); near.addLine(to: CGPoint(x: 0, y: 600)); near.close()
                UIColor(red: 0.25, green: 0.55, blue: 0.33, alpha: 1).setFill(); near.fill()
            } else {
                UIColor(red: 1, green: 0.95, blue: 0.75, alpha: 1).setFill()
                cg.fillEllipse(in: CGRect(x: 360, y: 250, width: 180, height: 180))
                UIColor(red: 0.16, green: 0.36, blue: 0.56, alpha: 1).setFill()
                cg.fill(CGRect(x: 0, y: 360, width: 900, height: 240))
                UIColor(red: 1, green: 0.85, blue: 0.55, alpha: 0.7).setFill()
                for i in 0..<5 {
                    let w = CGFloat(160 - i * 25)
                    cg.fill(CGRect(x: 450 - w / 2, y: CGFloat(385 + i * 30), width: w, height: 6))
                }
            }
        }
    }
}
#endif

// MARK: - Old Church Slavonic texts (UCS font encoding → Unicode)

// Up to 3.5 Church Slavonic was typed as Latin letters, digits and signs that only looked right
// in a UCS-encoded font ("ГDи бж\е мо1й"). This converts such text to real Unicode, which the
// Ponomar font shows and the SLKey keyboard edits.
//
// Mapping table: UcsToUnicode from "cuconverter-LO" (https://github.com/slavonic/cuconverter-LO).
// Copyright (c) 2016 Aleksandr Andreev, Slavonic Computing Initiative. MIT License:
// Permission is hereby granted, free of charge, to any person obtaining a copy of this software and
// associated documentation files (the "Software"), to deal in the Software without restriction,
// including without limitation the rights to use, copy, modify, merge, publish, distribute,
// sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions: The above copyright notice and this
// permission notice shall be included in all copies or substantial portions of the Software.
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT
// NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
// NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM,
// DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
enum UCSConverter {

    // One UCS character → its Unicode text. Characters not listed stay as they are.
    private static let table: [Character: String] = [
        "\u{456}": "\u{456}\u{308}",
        "\u{443}": "\u{A64B}",
        "\u{21}": "\u{21}",
        "\u{23}": "\u{486}",
        "\u{24}": "\u{486}\u{301}",
        "\u{25}": "\u{486}\u{300}",
        "\u{26}": "\u{483}",
        "\u{28}": "\u{28}",
        "\u{29}": "\u{29}",
        "\u{2A}": "\u{A673}",
        "\u{2B}": "\u{2DE1}\u{487}",
        "\u{2C}": "\u{2C}",
        "\u{2D}": "\u{2D}",
        "\u{2E}": "\u{2E}",
        "\u{2F}": "\u{2F}",
        "\u{30}": "\u{43E}\u{301}",
        "\u{31}": "\u{301}",
        "\u{32}": "\u{300}",
        "\u{33}": "\u{486}",
        "\u{34}": "\u{486}\u{301}",
        "\u{35}": "\u{486}\u{300}",
        "\u{36}": "\u{311}",
        "\u{37}": "\u{483}",
        "\u{38}": "\u{33E}",
        "\u{39}": "\u{436}\u{483}",
        "\u{3A}": "\u{3A}",
        "\u{3B}": "\u{3B}",
        "\u{3C}": "\u{2DEF}",
        "\u{3D}": "\u{2DE9}\u{487}",
        "\u{3E}": "\u{2DEC}\u{487}",
        "\u{3F}": "\u{2DF1}\u{487}",
        "\u{40}": "\u{300}",
        "\u{41}": "\u{430}\u{300}",
        "\u{42}": "\u{463}\u{311}",
        "\u{43}": "\u{2DED}\u{487}",
        "\u{44}": "\u{434}\u{2DED}\u{487}",
        "\u{45}": "\u{435}\u{300}",
        "\u{46}": "\u{472}",
        "\u{47}": "\u{433}\u{483}",
        "\u{48}": "\u{461}\u{301}",
        "\u{49}": "\u{406}",
        "\u{4A}": "\u{456}\u{300}",
        "\u{4B}": "\u{A656}\u{486}",
        "\u{4C}": "\u{43B}\u{2DE3}",
        "\u{4D}": "\u{476}",
        "\u{4E}": "\u{47A}\u{486}",
        "\u{4F}": "\u{47A}",
        "\u{50}": "\u{470}",
        "\u{51}": "\u{47C}",
        "\u{52}": "\u{440}\u{483}",
        "\u{53}": "\u{467}\u{300}",
        "\u{54}": "\u{47E}",
        "\u{55}": "\u{41E}\u{443}",
        "\u{56}": "\u{474}",
        "\u{57}": "\u{460}",
        "\u{58}": "\u{46E}",
        "\u{59}": "\u{A64B}\u{300}",
        "\u{5A}": "\u{466}",
        "\u{5B}": "\u{5B}",
        "\u{5C}": "\u{483}",
        "\u{5D}": "\u{5D}",
        "\u{5E}": "\u{311}",
        "\u{5F}": "\u{33E}",
        "\u{61}": "\u{430}\u{301}",
        "\u{62}": "\u{2DEA}\u{487}",
        "\u{63}": "\u{2DED}\u{487}",
        "\u{64}": "\u{2DE3}",
        "\u{65}": "\u{435}\u{301}",
        "\u{66}": "\u{473}",
        "\u{67}": "\u{2DE2}\u{487}",
        "\u{68}": "\u{44B}\u{301}",
        "\u{69}": "\u{456}",
        "\u{6A}": "\u{456}\u{301}",
        "\u{6B}": "\u{A657}\u{486}",
        "\u{6C}": "\u{43B}\u{483}",
        "\u{6D}": "\u{477}",
        "\u{6E}": "\u{47B}\u{486}",
        "\u{6F}": "\u{47B}",
        "\u{70}": "\u{471}",
        "\u{71}": "\u{47D}",
        "\u{72}": "\u{440}\u{2DED}\u{487}",
        "\u{73}": "\u{467}\u{301}",
        "\u{74}": "\u{47F}",
        "\u{75}": "\u{1C82}\u{443}",
        "\u{76}": "\u{475}",
        "\u{77}": "\u{461}",
        "\u{78}": "\u{46F}",
        "\u{79}": "\u{A64B}\u{301}",
        "\u{7A}": "\u{467}",
        "\u{7B}": "\u{A64B}\u{311}",
        "\u{7C}": "\u{467}\u{486}\u{300}",
        "\u{7D}": "\u{438}\u{483}",
        "\u{7E}": "\u{301}",
        "\u{402}": "\u{475}\u{301}",
        "\u{403}": "\u{410}\u{486}\u{301}",
        "\u{201A}": "\u{201A}",
        "\u{453}": "\u{430}\u{486}\u{301}",
        "\u{201E}": "\u{201E}",
        "\u{2026}": "\u{46F}\u{483}",
        "\u{2020}": "\u{430}\u{311}",
        "\u{2021}": "\u{456}\u{311}",
        "\u{20AC}": "\u{2DE5}",
        "\u{2030}": "\u{467}\u{311}",
        "\u{409}": "\u{466}\u{486}",
        "\u{2039}": "\u{456}\u{483}",
        "\u{40A}": "\u{460}\u{486}",
        "\u{40C}": "\u{41E}\u{443}\u{486}\u{301}",
        "\u{40B}": "\u{A656}\u{486}\u{301}",
        "\u{40F}": "\u{47A}\u{486}\u{301}",
        "\u{452}": "\u{475}\u{2DE2}\u{487}",
        "\u{2018}": "\u{2018}",
        "\u{2019}": "\u{2019}",
        "\u{201C}": "\u{201C}",
        "\u{201D}": "\u{201D}",
        "\u{2022}": "\u{2DE4}",
        "\u{2013}": "\u{2013}",
        "\u{2014}": "\u{2014}",
        "\u{2122}": "\u{442}\u{483}",
        "\u{459}": "\u{467}\u{486}",
        "\u{203A}": "\u{475}\u{311}",
        "\u{45A}": "\u{461}\u{486}",
        "\u{45C}": "\u{1C82}\u{443}\u{486}\u{301}",
        "\u{45B}": "\u{A657}\u{486}\u{301}",
        "\u{45F}": "\u{47B}\u{486}\u{301}",
        "\u{40E}": "\u{41E}\u{443}\u{486}",
        "\u{45E}": "\u{1C82}\u{443}\u{486}",
        "\u{408}": "\u{406}\u{486}\u{301}",
        "\u{A4}": "\u{482}",
        "\u{490}": "\u{410}\u{486}",
        "\u{A6}": "\u{445}\u{483}",
        "\u{A7}": "\u{447}\u{483}",
        "\u{401}": "\u{463}\u{300}",
        "\u{A9}": "\u{441}\u{483}",
        "\u{AB}": "\u{AB}",
        "\u{AC}": "\u{AC}",
        "\u{AE}": "\u{440}\u{2DE3}",
        "\u{407}": "\u{406}\u{486}",
        "\u{B0}": "\u{A67E}",
        "\u{B1}": "\u{A657}\u{486}\u{300}",
        "\u{406}": "\u{406}",
        "\u{491}": "\u{430}\u{486}",
        "\u{B5}": "\u{443}",
        "\u{B6}": "\u{B6}",
        "\u{B7}": "\u{B7}",
        "\u{451}": "\u{463}\u{301}",
        "\u{2116}": "\u{430}\u{483}",
        "\u{454}": "\u{454}",
        "\u{BB}": "\u{BB}",
        "\u{458}": "\u{456}\u{486}\u{301}",
        "\u{405}": "\u{405}",
        "\u{455}": "\u{455}",
        "\u{457}": "\u{456}\u{486}",
        "\u{410}": "\u{410}",
        "\u{411}": "\u{411}",
        "\u{412}": "\u{412}",
        "\u{413}": "\u{413}",
        "\u{414}": "\u{414}",
        "\u{415}": "\u{415}",
        "\u{416}": "\u{416}",
        "\u{417}": "\u{417}",
        "\u{418}": "\u{418}",
        "\u{419}": "\u{419}",
        "\u{41A}": "\u{41A}",
        "\u{41B}": "\u{41B}",
        "\u{41C}": "\u{41C}",
        "\u{41D}": "\u{41D}",
        "\u{41E}": "\u{41E}",
        "\u{41F}": "\u{41F}",
        "\u{420}": "\u{420}",
        "\u{421}": "\u{421}",
        "\u{422}": "\u{422}",
        "\u{423}": "\u{423}",
        "\u{424}": "\u{424}",
        "\u{425}": "\u{425}",
        "\u{426}": "\u{426}",
        "\u{427}": "\u{427}",
        "\u{428}": "\u{428}",
        "\u{429}": "\u{429}",
        "\u{42A}": "\u{42A}",
        "\u{42B}": "\u{42B}",
        "\u{42C}": "\u{42C}",
        "\u{42D}": "\u{462}",
        "\u{42E}": "\u{42E}",
        "\u{42F}": "\u{A656}",
        "\u{430}": "\u{430}",
        "\u{431}": "\u{431}",
        "\u{432}": "\u{432}",
        "\u{433}": "\u{433}",
        "\u{434}": "\u{434}",
        "\u{435}": "\u{435}",
        "\u{436}": "\u{436}",
        "\u{437}": "\u{437}",
        "\u{438}": "\u{438}",
        "\u{439}": "\u{439}",
        "\u{43A}": "\u{43A}",
        "\u{43B}": "\u{43B}",
        "\u{43C}": "\u{43C}",
        "\u{43D}": "\u{43D}",
        "\u{43E}": "\u{43E}",
        "\u{43F}": "\u{43F}",
        "\u{440}": "\u{440}",
        "\u{441}": "\u{441}",
        "\u{442}": "\u{442}",
        "\u{444}": "\u{444}",
        "\u{445}": "\u{445}",
        "\u{446}": "\u{446}",
        "\u{447}": "\u{447}",
        "\u{448}": "\u{448}",
        "\u{449}": "\u{449}",
        "\u{44A}": "\u{44A}",
        "\u{44B}": "\u{44B}",
        "\u{44C}": "\u{44C}",
        "\u{44D}": "\u{463}",
        "\u{44E}": "\u{44E}",
        "\u{44F}": "\u{A657}",
    ]

    static func toUnicode(_ text: String) -> String {
        var result = ""
        result.reserveCapacity(text.count * 2)
        for ch in text {
            if let mapped = table[ch] { result += mapped } else { result.append(ch) }
        }
        return result
    }

    /// True if the text looks like UCS-encoded Church Slavonic: Cyrillic letters glued to digits or
    /// backslashes ("мо1й", "ст\ы1й"), and no real Church Slavonic Unicode yet.
    /// `minMatches`: 2 for a note body; 1 for a short title (titles often hold a single "ст\\го").
    static func looksLikeUCS(_ text: String?, minMatches: Int = 2) -> Bool {
        guard let text = text, !text.isEmpty, !ChurchSlavonic.contains(text) else { return false }
        let pattern = "\\p{Cyrillic}[0-9\\\\]|[\\\\][\\p{Cyrillic}a-z]"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return false }
        let range = NSRange(text.startIndex..., in: text)
        return regex.numberOfMatches(in: text, range: range) >= minMatches
    }
}

/// The text of a note before conversion, kept in a separate file next to the notes database
/// (the database and its schema are not touched). Never deleted by the app.
enum UCSOriginals {

    private static var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("ucs-originals.json")
    }

    private static func load() -> [String: [String: String]] {
        guard let data = try? Data(contentsOf: fileURL),
              let dict = try? JSONSerialization.jsonObject(with: data) as? [String: [String: String]] else { return [:] }
        return dict
    }

    private static func key(_ note: Notes) -> String {
        return note.objectID.uriRepresentation().absoluteString
    }

    static func original(of note: Notes) -> (name: String, text: String)? {
        guard let entry = load()[key(note)] else { return nil }
        return (entry["name"] ?? "", entry["text"] ?? "")
    }

    /// Keeps the first original: converting twice never overwrites it.
    @discardableResult
    static func keep(name: String?, text: String?, of note: Notes) -> Bool {
        var dict = load()
        if dict[key(note)] != nil { return true }
        dict[key(note)] = ["name": name ?? "", "text": text ?? "",
                           "saved": ISO8601DateFormatter().string(from: Date())]
        do {
            let data = try JSONSerialization.data(withJSONObject: dict, options: [.prettyPrinted, .sortedKeys])
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: fileURL, options: .atomic)
            return true
        } catch {
            return false
        }
    }
}

extension UIView {
    /// The first view of the given type in this view's subtree (depth-first).
    func firstSubview<T: UIView>(of type: T.Type) -> T? {
        for sub in subviews {
            if let match = sub as? T { return match }
            if let match = sub.firstSubview(of: type) { return match }
        }
        return nil
    }
}
