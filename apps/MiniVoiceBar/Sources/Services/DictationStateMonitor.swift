import Foundation
import CoreAudio
import CoreGraphics

/// 实时监听 macOS 系统听写开启/关闭状态：
/// 1. 分布式通知（DistributedNotificationCenter）：系统级毫秒响应 StartedListening / DidExitDictationMode 等
/// 2. 后台轮询：监控系统听写浮窗以及语音识别进程（speechrecognitiond）的音频活跃状态
final class DictationStateMonitor: @unchecked Sendable {
    private let pollQueue = DispatchQueue(label: "com.local.MiniVoiceBar.dictationMonitor", qos: .utility)
    private var timer: DispatchSourceTimer?
    private var lastActive = false
    private let onChange: @MainActor (Bool) -> Void

    init(onChange: @escaping @MainActor (Bool) -> Void) {
        self.onChange = onChange
    }

    func start() {
        stop()
        setupDistributedNotificationObservers()

        let timer = DispatchSource.makeTimerSource(queue: pollQueue)
        timer.schedule(deadline: .now(), repeating: .milliseconds(250), leeway: .milliseconds(50))
        timer.setEventHandler { [weak self] in
            self?.pollStateInBackground()
        }
        self.timer = timer
        timer.resume()
    }

    func stop() {
        removeDistributedNotificationObservers()
        timer?.cancel()
        timer = nil
    }

    /// 主动通知当前听写状态（例如用户点击退格中断听写时立即更新，避免轮询延迟）
    func notifyStateManually(_ active: Bool) {
        pollQueue.async { [weak self] in
            guard let self else { return }
            self.lastActive = active
            let callback = self.onChange
            Task { @MainActor in
                callback(active)
            }
        }
    }

    // MARK: - 分布式系统通知监听

    private func setupDistributedNotificationObservers() {
        let center = DistributedNotificationCenter.default()
        
        center.addObserver(
            self,
            selector: #selector(handleDictationStarted),
            name: NSNotification.Name("DictationIMNotificationStartedListening"),
            object: nil
        )
        center.addObserver(
            self,
            selector: #selector(handleDictationStarted),
            name: NSNotification.Name("DictationIMNotificationDidEnterDictationMode"),
            object: nil
        )
        center.addObserver(
            self,
            selector: #selector(handleDictationStopped),
            name: NSNotification.Name("DictationIMNotificationDidExitDictationMode"),
            object: nil
        )
        center.addObserver(
            self,
            selector: #selector(handleDictationStopped),
            name: NSNotification.Name("DictationIMNotificationStoppedListening"),
            object: nil
        )
    }

    private func removeDistributedNotificationObservers() {
        DistributedNotificationCenter.default().removeObserver(self)
    }

    @objc private func handleDictationStarted() {
        notifyStateManually(true)
    }

    @objc private func handleDictationStopped() {
        notifyStateManually(false)
    }

    // MARK: - 后台轮询兜底

    private func pollStateInBackground() {
        let active = isDictationWindowVisible() || isSpeechRecognitionAudioRunning()
        guard active != lastActive else { return }
        lastActive = active

        let callback = onChange
        Task { @MainActor in
            callback(active)
        }
    }

    /// 检查是否存在系统听写进程（如 DictationIM）的在屏浮窗
    private func isDictationWindowVisible() -> Bool {
        guard let windowList = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements],
            kCGNullWindowID
        ) as? [[String: Any]] else {
            return false
        }

        for info in windowList {
            if let owner = info[kCGWindowOwnerName as String] as? String,
               owner.localizedCaseInsensitiveContains("dictation") {
                return true
            }
        }
        return false
    }

    /// 检查系统语音识别核心进程（com.apple.SpeechRecognitionCore.speechrecognitiond）是否正处于运行录音态
    /// 比检测全局默认麦克风更精准，不会被外置常开麦克风干扰
    private func isSpeechRecognitionAudioRunning() -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyProcessObjectList,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        let sizeStatus = AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size)
        guard sizeStatus == noErr && size > 0 else { return false }

        let count = Int(size) / MemoryLayout<AudioObjectID>.size
        var processObjects = [AudioObjectID](repeating: 0, count: count)
        let listStatus = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &processObjects)
        guard listStatus == noErr else { return false }

        for pObj in processObjects {
            var bAddr = AudioObjectPropertyAddress(
                mSelector: kAudioProcessPropertyBundleID,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            var cfBundle: Unmanaged<CFString>?
            var bSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            let bStatus = AudioObjectGetPropertyData(pObj, &bAddr, 0, nil, &bSize, &cfBundle)
            guard bStatus == noErr, let bundleRef = cfBundle else { continue }
            let bundle = bundleRef.takeRetainedValue() as String

            if bundle.localizedCaseInsensitiveContains("speechrecognitiond") ||
               bundle.localizedCaseInsensitiveContains("dictation") {
                var isRunning: UInt32 = 0
                var rSize = UInt32(MemoryLayout<UInt32>.size)
                var rAddr = AudioObjectPropertyAddress(
                    mSelector: kAudioProcessPropertyIsRunning,
                    mScope: kAudioObjectPropertyScopeGlobal,
                    mElement: kAudioObjectPropertyElementMain
                )
                let rStatus = AudioObjectGetPropertyData(pObj, &rAddr, 0, nil, &rSize, &isRunning)
                if rStatus == noErr && isRunning != 0 {
                    return true
                }
            }
        }
        return false
    }
}
