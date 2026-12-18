// Copyright (c) Meta Platforms, Inc. and affiliates.
// All rights reserved.
import SwiftUI

@main
struct WAStickersThirdPartyApp: App {
    var body: some Scene {
        WindowGroup {
            StickerLibraryView()
                .preferredColorScheme(.light)
        }
    }
}
