//
//  BundleImage.swift
//  World
//

import AppKit
import SwiftUI

func bundleImage(_ name: String) -> Image {
    guard
        let url = Bundle.main.url(forResource: name, withExtension: "png"),
        let nsImage = NSImage(contentsOf: url)
    else {
        return Image(systemName: "photo")
    }
    return Image(nsImage: nsImage)
}
