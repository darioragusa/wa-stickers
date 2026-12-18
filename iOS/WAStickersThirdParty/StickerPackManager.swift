//
// Copyright (c) Meta Platforms, Inc. and affiliates.
// All rights reserved.
//
// This source code is licensed under the BSD-style license found in the
// LICENSE file in the root directory of this source tree.
//

import Foundation

/// Shared serialization queue used by the unchanged WhatsApp hand-off.
/// Sticker packs are loaded exclusively from StickerLibrary's SQLite database.
enum StickerPackManager {
    static let queue = DispatchQueue(label: "stickerPackQueue")
}
