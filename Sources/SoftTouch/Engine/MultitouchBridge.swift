import Darwin
import Foundation

// MARK: - MultitouchSupport C Structs (64-bit macOS, 96 bytes)

struct MTPoint {
    var x: Float
    var y: Float
}

struct MTVector {
    var position: MTPoint
    var velocity: MTPoint
}

struct MTTouch {
    var frame: Int32
    var timestamp: Double
    var identifier: Int32
    var state: Int32
    var fingerID: Int32
    var handID: Int32
    var normalized: MTVector
    var total: Float
    var pressure: Float
    var angle: Float
    var majorAxis: Float
    var minorAxis: Float
    var absolute: MTVector
    var field14: Int32
    var field15: Int32
    var density: Float
}

typealias MTDeviceRef = UnsafeMutableRawPointer
typealias MTActuatorRef = UnsafeMutableRawPointer
typealias MTContactCallback = @convention(c) (
    MTDeviceRef?,
    UnsafeMutableRawPointer?,
    Int32,
    Double,
    Int32
) -> Int32

/// Dynamic runtime bridge to Apple's private `MultitouchSupport.framework`.
/// Uses `dlopen` / `dlsym` so the binary compiles cleanly with standard SDKs and degrades gracefully.
final class MultitouchBridge {
    static let shared = MultitouchBridge()

    private typealias CreateListFn = @convention(c) () -> Unmanaged<CFArray>?
    private typealias CreateDefaultFn = @convention(c) () -> MTDeviceRef?
    private typealias ReleaseDeviceFn = @convention(c) (MTDeviceRef) -> Void
    private typealias DeviceStartFn = @convention(c) (MTDeviceRef, Int32) -> Int32
    private typealias DeviceStopFn = @convention(c) (MTDeviceRef) -> Void
    private typealias GetIDFn = @convention(c) (MTDeviceRef, UnsafeMutablePointer<UInt64>) -> Int32
    private typealias GetDimsFn = @convention(c) (MTDeviceRef, UnsafeMutablePointer<Int32>, UnsafeMutablePointer<Int32>) -> Int32
    private typealias BoolDeviceFn = @convention(c) (MTDeviceRef) -> Bool
    private typealias RegisterCallbackFn = @convention(c) (MTDeviceRef, MTContactCallback) -> Void
    private typealias UnregisterCallbackFn = @convention(c) (MTDeviceRef, MTContactCallback) -> Void
    private typealias SetForceResponseFn = @convention(c) (MTDeviceRef, Bool) -> Int32
    private typealias GetActuatorFn = @convention(c) (MTDeviceRef) -> MTActuatorRef?
    private typealias ActuatorOpenCloseFn = @convention(c) (MTActuatorRef) -> Int32
    private typealias ActuatorIsOpenFn = @convention(c) (MTActuatorRef) -> Bool
    private typealias ActuatorActuateFn = @convention(c) (MTActuatorRef, Int32, UInt32, Float, Float) -> Int32
    private typealias ActuatorGetSysFn = @convention(c) (MTActuatorRef) -> Int
    private typealias ActuatorSetSysFn = @convention(c) (MTActuatorRef, Int) -> Int32

    private let handle: UnsafeMutableRawPointer?

    private let fnCreateList: CreateListFn?
    private let fnCreateDefault: CreateDefaultFn?
    private let fnReleaseDevice: ReleaseDeviceFn?
    private let fnStart: DeviceStartFn?
    private let fnStop: DeviceStopFn?
    private let fnGetID: GetIDFn?
    private let fnGetDims: GetDimsFn?
    private let fnIsBuiltIn: BoolDeviceFn?
    private let fnSupportsForce: BoolDeviceFn?
    private let fnSupportsActuation: BoolDeviceFn?
    private let fnRegisterCallback: RegisterCallbackFn?
    private let fnUnregisterCallback: UnregisterCallbackFn?
    private let fnSetSystemForceResponse: SetForceResponseFn?
    private let fnGetActuator: GetActuatorFn?
    private let fnActuatorOpen: ActuatorOpenCloseFn?
    private let fnActuatorClose: ActuatorOpenCloseFn?
    private let fnActuatorIsOpen: ActuatorIsOpenFn?
    private let fnActuatorActuate: ActuatorActuateFn?
    private let fnActuatorGetSystemEnabled: ActuatorGetSysFn?
    private let fnActuatorSetSystemEnabled: ActuatorSetSysFn?

    var isAvailable: Bool {
        handle != nil && fnCreateList != nil
    }

    private init() {
        let path = "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport"
        let loadedHandle = dlopen(path, RTLD_NOW)
        self.handle = loadedHandle

        func load<T>(_ name: String, as type: T.Type) -> T? {
            guard let loadedHandle, let sym = dlsym(loadedHandle, name) else { return nil }
            return unsafeBitCast(sym, to: type)
        }

        self.fnCreateList = load("MTDeviceCreateList", as: CreateListFn.self)
        self.fnCreateDefault = load("MTDeviceCreateDefault", as: CreateDefaultFn.self)
        self.fnReleaseDevice = load("MTDeviceRelease", as: ReleaseDeviceFn.self)
        self.fnStart = load("MTDeviceStart", as: DeviceStartFn.self)
        self.fnStop = load("MTDeviceStop", as: DeviceStopFn.self)
        self.fnGetID = load("MTDeviceGetDeviceID", as: GetIDFn.self)
        self.fnGetDims = load("MTDeviceGetSensorSurfaceDimensions", as: GetDimsFn.self)
        self.fnIsBuiltIn = load("MTDeviceIsBuiltIn", as: BoolDeviceFn.self)
        self.fnSupportsForce = load("MTDeviceSupportsForce", as: BoolDeviceFn.self)
        self.fnSupportsActuation = load("MTDeviceSupportsActuation", as: BoolDeviceFn.self)
        self.fnRegisterCallback = load("MTRegisterContactFrameCallback", as: RegisterCallbackFn.self)
        self.fnUnregisterCallback = load("MTUnregisterContactFrameCallback", as: UnregisterCallbackFn.self)
        self.fnSetSystemForceResponse = load("MTDeviceSetSystemForceResponseEnabled", as: SetForceResponseFn.self)
        self.fnGetActuator = load("MTDeviceGetMTActuator", as: GetActuatorFn.self)
        self.fnActuatorOpen = load("MTActuatorOpen", as: ActuatorOpenCloseFn.self)
        self.fnActuatorClose = load("MTActuatorClose", as: ActuatorOpenCloseFn.self)
        self.fnActuatorIsOpen = load("MTActuatorIsOpen", as: ActuatorIsOpenFn.self)
        self.fnActuatorActuate = load("MTActuatorActuate", as: ActuatorActuateFn.self)
        self.fnActuatorGetSystemEnabled = load("MTActuatorGetSystemActuationsEnabled", as: ActuatorGetSysFn.self)
        self.fnActuatorSetSystemEnabled = load("MTActuatorSetSystemActuationsEnabled", as: ActuatorSetSysFn.self)
    }

    func connectedDevices() -> [(object: AnyObject, ref: MTDeviceRef, info: TrackpadHardwareInfo)] {
        guard let fnCreateList,
              let list = fnCreateList()?.takeRetainedValue() as? [AnyObject] else {
            return []
        }

        return list.map { obj in
            let ref = Unmanaged.passUnretained(obj).toOpaque()
            var deviceID: UInt64 = 0
            var w: Int32 = 0
            var h: Int32 = 0
            _ = fnGetID?(ref, &deviceID)
            _ = fnGetDims?(ref, &w, &h)

            let info = TrackpadHardwareInfo(
                deviceID: deviceID,
                isBuiltIn: fnIsBuiltIn?(ref) ?? false,
                supportsForce: fnSupportsForce?(ref) ?? false,
                supportsActuation: fnSupportsActuation?(ref) ?? false,
                widthMM: Double(w) / 100.0,
                heightMM: Double(h) / 100.0
            )
            return (obj, ref, info)
        }
    }

    func registerCallback(_ callback: MTContactCallback, on device: MTDeviceRef) {
        fnRegisterCallback?(device, callback)
    }

    func unregisterCallback(_ callback: MTContactCallback, on device: MTDeviceRef) {
        fnUnregisterCallback?(device, callback)
    }

    @discardableResult
    func startDevice(_ device: MTDeviceRef) -> Int32 {
        fnStart?(device, 0) ?? -1
    }

    func stopDevice(_ device: MTDeviceRef) {
        fnStop?(device)
    }

    @discardableResult
    func setSystemForceResponseEnabled(_ enabled: Bool, on device: MTDeviceRef) -> Int32 {
        fnSetSystemForceResponse?(device, enabled) ?? -1
    }

    /// Opens a dedicated default Force Touch actuator handle via `MTDeviceCreateDefault` -> `MTDeviceGetMTActuator`.
    /// Keeping this handle separate from multitouch frame streaming guarantees reliable actuation.
    func openDefaultActuator() -> (device: MTDeviceRef, actuator: MTActuatorRef)? {
        guard let device = fnCreateDefault?() else { return nil }
        guard let actuator = fnGetActuator?(device) else {
            fnReleaseDevice?(device)
            return nil
        }
        if fnActuatorIsOpen?(actuator) == false {
            _ = fnActuatorOpen?(actuator)
        }
        return (device, actuator)
    }

    func releaseDefaultActuator(device: MTDeviceRef, actuator: MTActuatorRef) {
        closeActuator(actuator)
        fnReleaseDevice?(device)
    }

    /// Returns the device's real system actuator via `MTDeviceGetMTActuator` and ensures it is open.
    func openDeviceActuator(for device: MTDeviceRef) -> MTActuatorRef? {
        guard let actuator = fnGetActuator?(device) else { return nil }
        if fnActuatorIsOpen?(actuator) == false {
            _ = fnActuatorOpen?(actuator)
        }
        return actuator
    }

    func closeActuator(_ actuator: MTActuatorRef) {
        if fnActuatorIsOpen?(actuator) == true {
            _ = fnActuatorClose?(actuator)
        }
    }

    func getSystemActuationsEnabled(on actuator: MTActuatorRef) -> Bool? {
        guard let raw = fnActuatorGetSystemEnabled?(actuator) else { return nil }
        return raw == 0 ? false : (raw == 1 ? true : nil)
    }

    @discardableResult
    func setSystemActuationsEnabled(_ enabled: Bool, on actuator: MTActuatorRef) -> Int32 {
        fnActuatorSetSystemEnabled?(actuator, enabled ? 1 : 0) ?? -1
    }

    /// Fires a single hardware Taptic Engine actuation directly on the open actuator.
    /// `amplitude` scales intensity smoothly in (0.0 ... 1.0]; the 5th argument MUST be 1.0 (0.0 mutes output).
    @discardableResult
    func actuate(_ actuator: MTActuatorRef, actuationID: Int32 = 1, amplitude: Float) -> Int32 {
        if fnActuatorIsOpen?(actuator) == false {
            _ = fnActuatorOpen?(actuator)
        }
        let result = fnActuatorActuate?(actuator, actuationID, 0, amplitude, 1.0) ?? -1
        if result != 0 {
            _ = fnActuatorOpen?(actuator)
            return fnActuatorActuate?(actuator, actuationID, 0, amplitude, 1.0) ?? -1
        }
        return result
    }
}
