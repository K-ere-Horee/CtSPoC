//
//  LoadingScreenView.swift
//  World
//

import SwiftUI

struct LoadingScreenView: View {
    var body: some View {
        ZStack {
            bundleImage("loading_screen")
                .resizable()
                .ignoresSafeArea()

            Color(red: 0x50 / 255, green: 0x52 / 255, blue: 0x77 / 255)
                .opacity(0.4)
                .ignoresSafeArea()

            VStack {
                HStack {
                    bundleImage("logo_cts")
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 220)
                    Spacer()
                }
                Spacer()
                HStack {
                    Text("Loading...")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Spacer()
                }
            }
            .padding(32)
        }
    }
}
