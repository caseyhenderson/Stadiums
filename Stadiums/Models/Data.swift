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

/// Loads the stadium photos and keeps them for reuse. All photos are .jpg.
@MainActor
final class ImageStore {
    static let shared = ImageStore()
    private static let scale: CGFloat = 2
    private var images: [String: CGImage] = [:]

    func image(name: String, label: String) -> Image {
        let image = images[name] ?? Self.loadImage(name: name) ?? Self.placeholder
        images[name] = image
        return Image(image, scale: Self.scale, label: Text(label))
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
