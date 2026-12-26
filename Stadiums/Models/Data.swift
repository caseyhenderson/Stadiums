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

/// The stadiums supplied with the app. Screens should read `UserData.stadiums` instead, so they can be given others.
let stadiumData: [Stadium] = {
    guard let file = Bundle.main.url(forResource: "stadiumData", withExtension: "json"),
          let data = try? Data(contentsOf: file) else { return [] }
    return decodeStadiums(from: data)
}()

/// Skips any stadium that can't be read, such as one in an unknown league, and keeps the rest.
func decodeStadiums(from data: Data) -> [Stadium] {
    let records = try? JSONDecoder().decode([Skippable<Stadium>].self, from: data)
    return records?.compactMap(\.value) ?? []
}

/// Lets one damaged record in a list be skipped without losing the others.
struct Skippable<Value: Decodable>: Decodable {
    let value: Value?
    init(from decoder: Decoder) throws { value = try? Value(from: decoder) }
}

/// How big to load a photo, in pixels along each side. Smaller ones use much less memory.
enum PhotoSize: Int {
    /// For 50-point photos in lists.
    case small = 150
    /// For the home screen's rows, and anywhere on the watch.
    case medium = 465
    /// For the stadium screen.
    case large = 750
}

/// Loads the stadium photos and keeps recent ones for reuse. All photos are .jpg.
@MainActor
final class ImageStore {
    static let shared = ImageStore()
    /// How wide a photo is, in points, on screens that don't resize it.
    static let naturalWidth: CGFloat = 250
    /// Unlike a dictionary, this empties itself when it's full or the device is short of memory.
    private let images: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.totalCostLimit = 40_000_000 // bytes
        return cache
    }()

    func image(name: String, size: PhotoSize, label: String) -> Image {
        let image = cachedImage(name: name, size: size) ?? Self.placeholder
        return Image(image, scale: CGFloat(image.width) / Self.naturalWidth, label: Text(label))
    }

    private func cachedImage(name: String, size: PhotoSize) -> CGImage? {
        let key = "\(name)-\(size.rawValue)" as NSString
        if let image = images.object(forKey: key) { return image }
        guard let image = Self.loadImage(name: name, size: size) else { return nil }
        images.setObject(image, forKey: key, cost: image.bytesPerRow * image.height)
        return image
    }

    /// Returns nil if the photo is missing or damaged, so the caller can show the placeholder.
    /// A photo smaller than `size` is loaded as it is, never enlarged.
    static func loadImage(name: String, size: PhotoSize) -> CGImage? {
        guard
            let url = Bundle.main.url(forResource: name, withExtension: "jpg"),
            let source = CGImageSourceCreateWithURL(url as NSURL, nil)
        else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: size.rawValue
        ] as CFDictionary)
    }

    /// A plain grey square, shown the same size as the photos so layouts don't change.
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
