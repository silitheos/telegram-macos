import FoundationUtils
import InAppSettings
import PickerHitTest
import SwiftSignalKit
import TelegramCore
import TelegramMedia
import TelegramUtils

public enum PickerFrames {
    private static var owners: [Weak<StickerGridMedia>] = []

    public static var isOn = false

    static func picture(_ file: TelegramMediaFile.Accessor) -> String? {
        guard isOn, file.isAnimatedSticker else { return nil }
        return pickerFrameKey(file.fileId.id) + (isLite(.stickers) ? ":still" : ":loop")
    }

    static func add(_ owner: StickerGridMedia) {
        owners = owners.filter { $0.value != nil } + [Weak(owner)]
    }

    public static func file(_ key: String, _ apply: @escaping (TelegramMediaFile) -> Void) -> Disposable? {
        guard let id = pickerFrameFile(key) else { return nil }
        for owner in owners.reversed() {
            if let request = owner.value?.frameFile(id, apply) { return request }
        }
        return nil
    }
}
