//
//  FishRarity+Presentation.swift
//  Rod
//

import Shared
import SwiftUI

extension FishRarity {
    var color: Color {
        switch self {
        case .common: return .gray
        case .rare: return .blue
        case .epic: return .purple
        case .legendary: return .orange
        }
    }
}
