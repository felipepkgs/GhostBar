import AppKit
import IOSurface

final class NativeStream {
    private typealias Main = @convention(c) () -> Unmanaged<AnyObject>?
    private typealias Handler = @convention(block) (Int32, UInt64, IOSurfaceRef?, CGDisplayStreamUpdate?) -> Void
    private typealias Create = @convention(c) (AnyObject, CFDictionary?, DispatchQueue, Handler) -> Unmanaged<CGDisplayStream>?
    private typealias Legacy = @convention(c) (UnsafeRawPointer?, DispatchQueue, Handler) -> Unmanaged<CGDisplayStream>?
    private static let sky = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_NOW)
    private static let library = dlopen("/System/Library/PrivateFrameworks/DFRFoundation.framework/DFRFoundation", RTLD_NOW)
    private var stream: CGDisplayStream?
    private(set) var callbacks = 0

    init?(legacy: Bool, receive: @escaping (IOSurfaceRef) -> Void) {
        let callback: Handler = { [weak self] status, _, surface, _ in
            self?.callbacks += 1
            guard self?.stream != nil, status == 0, let surface else { return }
            receive(surface)
        }
        let result: Unmanaged<CGDisplayStream>?
        if legacy {
            guard let sky = Self.sky, let create = dlsym(sky, "SLSDFRDisplayStreamCreate") else { return nil }
            result = unsafeBitCast(create, to: Legacy.self)(nil, .main, callback)
        } else {
            guard let library = Self.library,
                  let main = dlsym(library, "DFRTouchBarGetMain"),
                  let create = dlsym(library, "DFRTouchBarCreateDisplayStream"),
                  let bar = unsafeBitCast(main, to: Main.self)()?.takeUnretainedValue()
            else { return nil }
            result = unsafeBitCast(create, to: Create.self)(bar, nil, .main, callback)
        }
        guard let stream = result?.takeRetainedValue(), stream.start() == .success else { return nil }
        self.stream = stream
    }

    deinit { stream?.stop() }
}
