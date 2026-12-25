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
    private typealias DeviceStartFn = @convention(c) (MTDeviceRef, Int32) -> Int32
    private typealias DeviceStopFn = @convention(c) (MTDeviceRef) -> Void
    private typealias GetIDFn = @convention(c) (MTDeviceRef, UnsafeMutablePointer<UInt64>) -> Int32
    private typealias GetDimsFn = @convention(c) (MTDeviceRef, UnsafeMutablePointer<Int32>, UnsafeMutablePointer<Int32>) -> Int32
    private typealias BoolDeviceFn = @convention(c) (MTDeviceRef) -> Bool
    private typealias RegisterCallbackFn = @convention(c) (MTDeviceRef, MTContactCallback) -> Void
    private typealias UnregisterCallbackFn = @convention(c) (MTDeviceRef, MTContactCallback) -> Void
    private typealias SetForceResponseFn = @convention(c) (MTDeviceRef, Bool) -> Int32
    private typealias ActuatorCreateFn = @convention(c) (UInt64) -> MTActuatorRef?
    private typealias ActuatorOpenCloseFn = @convention(c) (MTActuatorRef) -> Int32
    private typealias ActuatorActuateFn = @convention(c) (MTActuatorRef, Int32, UInt32, Float, Float) -> Int32
    private typealias ActuatorSetSysFn = @convention(c) (MTActuatorRef, Bool) -> Int32

    private let handle: UnsafeMutableRawPointer?

    private let fnCreateList: CreateListFn?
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
    private let fnActuatorCreate: ActuatorCreateFn?
    private let fnActuatorOpen: ActuatorOpenCloseFn?
    private let fnActuatorClose: ActuatorOpenCloseFn?
    private let fnActuatorActuate: ActuatorActuateFn?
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
        self.fnActuatorCreate = load("MTActuatorCreateFromDeviceID", as: ActuatorCreateFn.self)
        self.fnActuatorOpen = load("MTActuatorOpen", as: ActuatorOpenCloseFn.self)
        self.fnActuatorClose = load("MTActuatorClose", as: ActuatorOpenCloseFn.self)
        self.fnActuatorActuate = load("MTActuatorActuate", as: ActuatorActuateFn.self)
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

    func createAndOpenActuator(for deviceID: UInt64) -> MTActuatorRef? {
        guard let actuator = fnActuatorCreate?(deviceID) else { return nil }
        _ = fnActuatorOpen?(actuator)
        return actuator
    }

    func closeActuator(_ actuator: MTActuatorRef) {
        _ = fnActuatorClose?(actuator)
    }

    @discardableResult
    func setSystemActuationsEnabled(_ enabled: Bool, on actuator: MTActuatorRef) -> Int32 {
        fnActuatorSetSystemEnabled?(actuator, enabled) ?? -1
    }

    @discardableResult
    func actuate(_ actuator: MTActuatorRef, actuationID: Int32) -> Int32 {
        fnActuatorActuate?(actuator, actuationID, 0, 0.0, 0.0) ?? -1
    }
}
