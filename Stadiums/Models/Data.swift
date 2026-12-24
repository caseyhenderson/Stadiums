//
//  Data.swift
//  Stadiums
//
//  Created by Casey Henderson on 02/04/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
//

import UIKit
import SwiftUI
import CoreLocation
import ImageIO

// This is the model, from which we extract data from the JSON
let stadiumData: [Stadium] = load("stadiumData.json")
// stadiumData is our variable for this
func load<T: Decodable>(_ filename: String) -> T {
    let data: Data
    // error handling, standard stuff.
    guard let file = Bundle.main.url(forResource: filename, withExtension: nil)
        else {
            fatalError("Couldn't find \(filename) in main bundle.")
    }
    
    do {
        data = try Data(contentsOf: file)
    } catch {
        fatalError("Couldn't load \(filename) from main bundle:\n\(error)")
    }
    
    do {
        let decoder = JSONDecoder()
        return try decoder.decode(T.self, from: data)
    } catch {
        fatalError("Couldn't parse \(filename) as \(T.self):\n\(error)")
    }
}

/// Loads the stadium photos and keeps them for reuse. All photos are .jpg.
final class ImageStore {
    static let shared = ImageStore()
    private static let scale: CGFloat = 2
    private var images: [String: CGImage] = [:]

    func image(name: String) -> Image {
        let image = images[name] ?? Self.loadImage(name: name) ?? Self.placeholder
        images[name] = image
        return Image(image, scale: Self.scale, label: Text(name))
    }

    /// Returns nil if the photo is missing or damaged, so the caller can show the placeholder.
    static func loadImage(name: String) -> CGImage? {
        guard
            let url = Bundle.main.url(forResource: name, withExtension: "jpg"),
            let source = CGImageSourceCreateWithURL(url as NSURL, nil)
        else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    /// A plain grey square, the same size as the photos so layouts don't change.
    static let placeholder: CGImage = {
        let side = 500
        let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(red: 0.6, green: 0.6, blue: 0.6, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        return context.makeImage()!
    }()
}
