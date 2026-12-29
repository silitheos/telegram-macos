import Foundation
import FoundationUtils
import InAppSettings
import PickerHitTest
import PlatformServices
import Postbox
import SwiftSignalKit
import TelegramContext
import TelegramCore
import TelegramMedia
import TelegramUtils

protocol PickerFrameOwner: AnyObject {
    var context: any AccountContextProtocol { get }
    func frameFile(_ id: Int64, _ apply: @escaping (TelegramMediaFile) -> Void) -> Disposable?
}

public enum PickerFrames {
    private struct Owner {
        weak var value: PickerFrameOwner?
    }

    private static var owners: [Owner] = []

    static private(set) var isOn = false

    public static func install(_ source: FrameSourceProviding) {
        source.resolve(String(pickerFramesPrefix.dropLast())) { name in
            guard let id = Int64(name) else { return nil }
            return FrameSourceResolved(descriptor: FrameSourceDescriptor(contentId: name)) { reply in
                let request = bytes(id).start(next: reply)
                return { request.dispose() }
            }
        }
        isOn = true
    }

    static func picture(_ file: TelegramMediaFile.Accessor) -> String? {
        guard isOn, file.isAnimatedSticker else { return nil }
        return pickerFrameKey(file.fileId.id) + (isLite(.stickers) ? ":still" : ":loop")
    }

    static func add(_ owner: PickerFrameOwner) {
        owners = owners.filter { $0.value != nil } + [Owner(value: owner)]
    }

    private static func bytes(_ id: Int64) -> Signal<FrameSourceLoaded?, NoError> {
        let found = Signal<(TelegramMediaFile, MediaBox)?, NoError> { subscriber in
            for case let owner? in owners.reversed().map(\.value) {
                let box = owner.context.account.postbox.mediaBox
                if let request = owner.frameFile(id, { subscriber.putNext(($0, box)) }) { return request }
            }
            subscriber.putNext(nil)
            return EmptyDisposable
        }
        return found |> runOn(.mainQueue()) |> take(1) |> mapToSignal { found in
            guard let (file, box) = found else { return .single(nil) }
            let reference = file.packFileReference
            let fetch = fetchedMediaResource(mediaBox: box, userLocation: reference.userLocation, userContentType: reference.userContentType,
                                             reference: reference.resourceReference(file.resource))
            let data = box.resourceData(file.resource) |> filter { $0.complete } |> take(1) |> deliverOnPrepareQueue
            return Signal { subscriber in
                let loading = fetch.start()
                let reading = data.start(next: { data in
                    let bytes = try? Data(contentsOf: URL(fileURLWithPath: data.path))
                    subscriber.putNext(bytes.map { FrameSourceLoaded(data: $0, tintable: file.isCustomTemplateEmoji) })
                })
                return ActionDisposable { loading.dispose(); reading.dispose() }
            }
        }
    }
}
