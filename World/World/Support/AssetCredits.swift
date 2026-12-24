//
//  AssetCredits.swift
//  World
//
//  Third-party asset attributions shown by `CreditsView`. Covers every CC BY / MIT asset bundled in
//  `World/World/Assets` and `Rod/Rod/Assets`; CC0 and project-made assets need no credit. Titles,
//  authors, and licenses follow each work's source page, not the asset repo's `Source_Log.md`, whose
//  names are incomplete for a few models.
//

import Foundation

enum AssetLicense {
    case ccBy4
    case mit

    var name: String {
        switch self {
        case .ccBy4: "CC BY 4.0"
        case .mit: "MIT License"
        }
    }

    var url: URL? {
        switch self {
        case .ccBy4: URL(string: "https://creativecommons.org/licenses/by/4.0/")
        case .mit: URL(string: "https://github.com/mrdoob/three.js/blob/dev/LICENSE")
        }
    }
}

struct AssetCredit: Identifiable {
    let title: String
    let author: String
    let source: String
    let url: URL?
    let license: AssetLicense

    var id: String { title }

    static func sketchfab(_ title: String, by author: String, path: String) -> AssetCredit {
        AssetCredit(
            title: title,
            author: author,
            source: "Sketchfab",
            url: URL(string: "https://sketchfab.com/3d-models/\(path)"),
            license: .ccBy4
        )
    }
}

struct AssetCreditGroup: Identifiable {
    let name: String
    let credits: [AssetCredit]

    var id: String { name }
}

enum AssetCredits {
    static let groups: [AssetCreditGroup] = [
        AssetCreditGroup(name: "Fish", credits: fish),
        AssetCreditGroup(name: "Dock and Fishing Gear", credits: gear),
        AssetCreditGroup(name: "Lake Environment", credits: environment),
    ]

    /// CC BY 4.0 section 3(a)(1)(B) requires saying that the works were changed.
    static let modificationNotice =
        "The 3D models above were modified for this game, including changes to scale, geometry, textures, and animation."

    private static let fish: [AssetCredit] = [
        .sketchfab(
            "Blue Marlin", by: "An Evil Sonic (Gotta_go_evil_Fast)",
            path: "blue-marlin-7d5e0636ff5e4d41820b30aefc0669ba"),
        // Bluefin Tuna in game.
        .sketchfab(
            "Tuna Fish", by: "GoldenZtuff (dhjwdwd)",
            path: "tuna-fish-642c6515d893474a8fc8f129491efcac"),
        // Mekong Giant Catfish in game.
        .sketchfab(
            "Ikan Patin", by: "Haruki (HarukiSabarexa)",
            path: "ikan-patin-d9e7f483b33c4f1cbd74a5eed9b97f8f"),
        .sketchfab(
            "Sailfish", by: "Mateus Schwaab (Mehrus)",
            path: "sailfish-5c7b14e21fba4eefad77c84edccfc9d2"),
    ]

    private static let gear: [AssetCredit] = [
        .sketchfab(
            "Old pier (Game ready)", by: "PT34",
            path: "old-pier-game-ready-3c21842960a74452a13609a584f38762"),
        .sketchfab(
            "Fishing Rod, Rigged and Animated", by: "Ergin ERYILDIR (ergin3d.com)",
            path: "fishing-rod-rigged-and-animated-78991bf44cf54acb8660bef317d72c7a"),
        .sketchfab(
            "Rusty Metal Bucket", by: "MaX3Dd",
            path: "rusty-metal-bucket-eaf96841066648b1aaa00d3d31b84630"),
        .sketchfab(
            "Fishing Tackle Box", by: "Sebastian Webster (Sebastian.Hamish.Webster)",
            path: "fishing-tackle-box-cdadbdff6b2c48c394d0120ec0e2370b"),
    ]

    private static let environment: [AssetCredit] = [
        AssetCredit(
            title: "waternormals.jpg",
            author: "three.js authors",
            source: "GitHub",
            url: URL(string: "https://github.com/mrdoob/three.js/blob/dev/examples/textures/waternormals.jpg"),
            license: .mit
        ),
        // tree_01, whose bark texture the regenerated trees and shrub still use.
        .sketchfab(
            "Low-Poly Game-Ready Spruce Tree", by: "Dark_Knife15",
            path: "low-poly-game-ready-spruce-tree-ef06bbc949b64e81a5016e18d3263416"),
        // The rest are the Sketchfab versions of tree_02/03, grass, reed, and rocks. Remove them once
        // the generated replacements (asset repo CP50) ship in `Assets/Environment`.
        .sketchfab(
            "Low-Poly And Realistic Trees For Tropical Areas", by: "Chenuka Wijesundara (chenuka_wy)",
            path: "low-poly-and-realistic-trees-for-tropical-areas-538245447f80470c8f8f720d534ee12b"),
        .sketchfab(
            "Palm Tree Realistic", by: "00amza",
            path: "palm-tree-realistic-ced3b31f14f940d0b7480a83e6f8c9c0"),
        .sketchfab(
            "Realistics grass 07", by: "POLYSCAN (POLYSCAN3D)",
            path: "realistics-grass-07-475ee85b733c4ae9934d5dc6df442023"),
        .sketchfab(
            "Cattail Plant", by: "SXuno",
            path: "cattail-plant-c50630051edd4a7daa9708f6b31c021f"),
        .sketchfab(
            "Gray Lake Rock", by: "bilgehan.korkmaz",
            path: "gray-lake-rock-efc76e8b35c847d78c1ba0253806bc55"),
        .sketchfab(
            "Mossy Rock", by: "electronshaman",
            path: "mossy-rock-deefa362c8504e9cbae5e5981a66681f"),
        .sketchfab(
            "Low Poly Rock Formation", by: "MalsumGaming",
            path: "low-poly-rock-formation-3c8bba7c8c444fc0b7e1b40d1f59ca04"),
    ]

    /// The MIT License requires its copyright and permission notice to ship with the texture.
    static let threeJSLicense = """
        waternormals.jpg: The MIT License. Copyright © 2010-2026 three.js authors

        Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

        The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

        THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
        """
}
