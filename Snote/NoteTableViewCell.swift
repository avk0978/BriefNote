//
//  NoteTableViewCell.swift
//  Snote
//
//  Created by Andrey Kolpakov on 05.12.2017.
//  Copyright © 2017 Andrey Kolpakov. All rights reserved.
//

import UIKit

class NoteTableViewCell: UITableViewCell {

    @IBOutlet weak var imageCell: UIImageView!
    @IBOutlet weak var nameCell: UILabel!
    @IBOutlet weak var textCell: UILabel!
    @IBOutlet weak var dateCell: UILabel!
    
    private var nameFont: UIFont?
    private var textFont: UIFont?

    override func awakeFromNib() {
        super.awakeFromNib()
        nameFont = nameCell.font
        textFont = textCell.font
    }

    func applyChurchSlavonicFont(name: String?, text: String?) {
        // A Church Slavonic note gets a Church Slavonic title too.
        if let base = nameFont { nameCell.font = ChurchSlavonic.font(for: (name ?? "") + (text ?? ""), base: base) }
        if let base = textFont { textCell.font = ChurchSlavonic.font(for: text, base: base) }
    }

    override func setSelected(_ selected: Bool, animated: Bool) {
        super.setSelected(selected, animated: animated)

        // Configure the view for the selected state
    }

}
