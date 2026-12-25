//
//  SessionConfiguration.swift
//  Shared
//  Created by Calzy Akmal Indyramdhani on 16/07/26.
//

import Foundation

public enum SessionConfiguration {

    public static let bleServiceUUID = "6E9B0001-2B5A-4F1E-9C3D-2B1A6E9B0001"

    /// Rod -> World, unreliable, never fragmented.
    public static let bleStateCharacteristicUUID = "6E9B0002-2B5A-4F1E-9C3D-2B1A6E9B0001"

    /// Rod -> World, reliable.
    public static let bleReliableOutCharacteristicUUID = "6E9B0003-2B5A-4F1E-9C3D-2B1A6E9B0001"

    /// World -> Rod, reliable.
    public static let bleCommandCharacteristicUUID = "6E9B0004-2B5A-4F1E-9C3D-2B1A6E9B0001"

}
