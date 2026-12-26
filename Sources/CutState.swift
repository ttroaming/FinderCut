import Foundation

/// 记录“剪贴板里的文件是不是用 ⌘X 放进去的”。
/// 只依赖剪贴板的 changeCount 和类型，不读取内容。
final class CutState {
    private let changeCount: () -> Int
    private let hasFiles: () -> Bool
    private let now: () -> Date
    private var pending: (before: Int, deadline: Date)?
    private var cutCount: Int?

    init(changeCount: @escaping () -> Int, hasFiles: @escaping () -> Bool,
         now: @escaping () -> Date = Date.init) {
        self.changeCount = changeCount
        self.hasFiles = hasFiles
        self.now = now
    }

    /// 按下 ⌘X：等访达把文件写进剪贴板后才算剪切成功。
    /// 没选中文件时剪贴板不变，之前的剪切仍然有效。
    func beginCut() { pending = (changeCount(), now().addingTimeInterval(1.5)) }

    /// 按下 ⌘X 后剪贴板还没有任何变化。
    var isWaitingForCopy: Bool { pending.map { $0.before == changeCount() } ?? false }

    /// ⌘C 或粘贴完成后调用。
    func clear() { pending = nil; cutCount = nil }

    /// 剪切是否仍有效。剪贴板一旦被别的内容覆盖就自动失效。
    var isActive: Bool {
        let count = changeCount()
        if let p = pending {
            if now() > p.deadline {
                pending = nil
            } else if count != p.before {
                // 访达或剪贴板工具可能分几次写入，期限内持续跟随最新的计数。
                cutCount = hasFiles() ? count : nil
            }
        }
        if let c = cutCount, c != count { cutCount = nil }
        return cutCount != nil
    }
}
