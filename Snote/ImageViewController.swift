//
//  ImageViewController.swift
//  Snote
//
//  Created by Andrey Kolpakov on 07.12.2017.
//  Copyright © 2017 Andrey Kolpakov. All rights reserved.
//

import UIKit

// Full-screen photo of a note; tap to close.
class ImageViewController: UIViewController {

    @IBOutlet weak var imageView: UIImageView!
    var image: UIImage?

    override var prefersStatusBarHidden: Bool { return true }

    override func viewDidLoad() {
        super.viewDidLoad()
        imageView.image = image
    }

    @IBAction func exitImageVC(_ sender: UITapGestureRecognizer) {
        dismiss(animated: true, completion: nil)
    }
}
