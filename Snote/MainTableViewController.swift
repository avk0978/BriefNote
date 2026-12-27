//
//  MainTableViewController.swift
//  Snote
//
//  Created by Andrey Kolpakov on 04.12.2017.
//  Copyright © 2017 Andrey Kolpakov. All rights reserved.
//

import UIKit
import CoreData

class MainTableViewController: UITableViewController, NSFetchedResultsControllerDelegate {

    var notesArray: [Notes] = []
    var fetchResultsController: NSFetchedResultsController<Notes>!
    var searchNotes: [Notes] = []
    var searchController: UISearchController!

    private let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return formatter
    }()

    private var context: NSManagedObjectContext? {
        (UIApplication.shared.delegate as? AppDelegate)?.persistentContainer.viewContext
    }

    private var isSearching: Bool {
        searchController.isActive && !(searchController.searchBar.text ?? "").isEmpty
    }

    // Search in the title and in the text of a note.
    func filterContentFor(searchText text: String) {
        let query = text.lowercased()
        searchNotes = notesArray.filter { note in
            (note.name ?? "").lowercased().contains(query) || (note.text ?? "").lowercased().contains(query)
        }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = NSLocalizedString("Notes", comment: "Notes")
        navigationController?.navigationBar.prefersLargeTitles = true

        // Search bar in the navigation bar.
        searchController = UISearchController(searchResultsController: nil)
        searchController.searchResultsUpdater = self
        searchController.obscuresBackgroundDuringPresentation = false
        navigationItem.searchController = searchController
        navigationItem.hidesSearchBarWhenScrolling = false
        definesPresentationContext = true

        // Load notes from Core Data, newest first.
        let fetchRequest: NSFetchRequest<Notes> = Notes.fetchRequest()
        fetchRequest.sortDescriptors = [NSSortDescriptor(key: "date", ascending: false)]
        if let context = context {
            fetchResultsController = NSFetchedResultsController(fetchRequest: fetchRequest, managedObjectContext: context, sectionNameKeyPath: nil, cacheName: nil)
            fetchResultsController.delegate = self
            do {
                try fetchResultsController.performFetch()
                notesArray = fetchResultsController.fetchedObjects ?? []
            } catch {
                print(error.localizedDescription)
            }
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        #if DEBUG
        DemoContent.showScreenIfRequested(from: self)
        #endif
    }

    // MARK: - Table view data source

    override func numberOfSections(in tableView: UITableView) -> Int {
        return 1
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return isSearching ? searchNotes.count : notesArray.count
    }

    func notesToDisplayAt(_ indexPath: IndexPath) -> Notes {
        return isSearching ? searchNotes[indexPath.row] : notesArray[indexPath.row]
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let note = notesToDisplayAt(indexPath)
        let cell = tableView.dequeueReusableCell(withIdentifier: "Cell", for: indexPath) as! NoteTableViewCell
        cell.accessoryType = note.block ? .checkmark : .none
        cell.nameCell.text = note.name
        cell.textCell.text = note.text
        cell.applyChurchSlavonicFont(name: note.name, text: note.text)
        cell.dateCell.text = note.date.map { dateFormatter.string(from: $0) }
        // No photo (or the 3.5 camera placeholder): no picture, the text uses the whole row.
        let photo = NoteStore.photo(from: note.image)
        cell.imageCell.image = photo
        cell.imageCell.isHidden = photo == nil
        return cell
    }

    // MARK: - Swipe actions

    override func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        let note = notesToDisplayAt(indexPath)

        let blockTitle = note.block ? NSLocalizedString("Unblock", comment: "Unblock") : NSLocalizedString("Block", comment: "Block")
        let block = UIContextualAction(style: .normal, title: blockTitle) { [weak self] _, _, done in
            note.block.toggle()
            self?.saveContext(errorMessage: NSLocalizedString("Could not save the note", comment: "Save error"))
            self?.tableView.reloadData()
            done(true)
        }
        block.backgroundColor = UIColor(red: 0.24, green: 0.67, blue: 0.97, alpha: 1)

        let share = UIContextualAction(style: .normal, title: NSLocalizedString("Send", comment: "Send")) { [weak self] _, view, done in
            self?.share(note, from: view)
            done(true)
        }
        share.backgroundColor = UIColor(red: 0.11, green: 0.75, blue: 0.14, alpha: 1)

        let delete = UIContextualAction(style: .destructive, title: NSLocalizedString("Delete", comment: "Delete")) { [weak self] _, _, done in
            guard let self = self, let context = self.context else { done(false); return }
            self.searchController.isActive = false
            context.delete(note)
            self.saveContext(errorMessage: NSLocalizedString("Could not delete the note", comment: "Delete error"))
            done(true)
        }

        // A blocked note cannot be deleted.
        let actions = note.block ? [block, share] : [delete, share, block]
        let configuration = UISwipeActionsConfiguration(actions: actions)
        configuration.performsFirstActionWithFullSwipe = false
        return configuration
    }

    private func share(_ note: Notes, from sourceView: UIView) {
        var message = ""
        if let name = note.name, !name.isEmpty {
            message = NSLocalizedString("Note", comment: "Note") + ": " + name + "\n"
        }
        if let text = note.text {
            message += text
        }
        var items: [Any] = [message]
        if let image = NoteStore.photo(from: note.image) {
            items.append(image)
        }
        let activityController = UIActivityViewController(activityItems: items, applicationActivities: nil)
        activityController.popoverPresentationController?.sourceView = sourceView
        present(activityController, animated: true, completion: nil)
    }

    private func saveContext(errorMessage: String) {
        guard let context = context, context.hasChanges else { return }
        do {
            try context.save()
        } catch {
            context.rollback()
            let alert = UIAlertController(title: nil, message: errorMessage, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: NSLocalizedString("OK", comment: "OK"), style: .cancel, handler: nil))
            present(alert, animated: true, completion: nil)
        }
    }

    // MARK: - Fetched results controller

    func controllerWillChangeContent(_ controller: NSFetchedResultsController<NSFetchRequestResult>) {
        if isSearching { return }
        tableView.beginUpdates()
    }

    func controller(_ controller: NSFetchedResultsController<NSFetchRequestResult>, didChange anObject: Any, at indexPath: IndexPath?, for type: NSFetchedResultsChangeType, newIndexPath: IndexPath?) {
        notesArray = controller.fetchedObjects as? [Notes] ?? []
        if isSearching { return }
        switch type {
        case .insert:
            if let newIndexPath = newIndexPath { tableView.insertRows(at: [newIndexPath], with: .fade) }
        case .delete:
            if let indexPath = indexPath { tableView.deleteRows(at: [indexPath], with: .fade) }
        case .update:
            if let indexPath = indexPath { tableView.reloadRows(at: [indexPath], with: .fade) }
        case .move:
            if let indexPath = indexPath, let newIndexPath = newIndexPath {
                tableView.moveRow(at: indexPath, to: newIndexPath)
            }
        @unknown default:
            break
        }
    }

    func controllerDidChangeContent(_ controller: NSFetchedResultsController<NSFetchRequestResult>) {
        notesArray = controller.fetchedObjects as? [Notes] ?? []
        if isSearching {
            filterContentFor(searchText: searchController.searchBar.text ?? "")
            tableView.reloadData()
            return
        }
        tableView.endUpdates()
    }

    // MARK: - Navigation

    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        if segue.identifier == "detailSegue", let indexPath = tableView.indexPathForSelectedRow {
            let detailViewController = segue.destination as! DetailViewController
            detailViewController.note = notesToDisplayAt(indexPath)
            detailViewController.delegate = self
        }
    }
}

extension MainTableViewController: UISearchResultsUpdating {
    func updateSearchResults(for searchController: UISearchController) {
        filterContentFor(searchText: searchController.searchBar.text ?? "")
        tableView.reloadData()
    }
}

extension MainTableViewController: SaveEditingDataToNotesListDelegate {
    func saveNote(_ note: Notes) {
        saveContext(errorMessage: NSLocalizedString("Could not save the note", comment: "Save error"))
        tableView.reloadData()
    }
}
