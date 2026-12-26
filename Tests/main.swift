import Foundation
var count = 1, files = false, t = Date()
func fresh() -> CutState { CutState(changeCount: { count }, hasFiles: { files }, now: { t }) }
func check(_ ok: Bool, _ name: String) { print(ok ? "通过" : "失败", name); if !ok { exit(1) } }

var s = fresh(); check(!s.isActive, "初始状态是普通粘贴")
s.beginCut(); check(!s.isActive, "没选中文件时不算剪切")
count += 1; files = true; check(s.isActive, "剪切文件后，粘贴为移动")
s.beginCut(); t += 2; check(s.isActive, "空按一次 ⌘X 不影响之前的剪切")
count += 1; check(!s.isActive, "剪贴板被覆盖后失效")
s = fresh(); s.beginCut(); s.clear(); count += 1; check(!s.isActive, "⌘X 后改按 ⌘C，粘贴为复制")
s = fresh(); s.beginCut(); t += 2; count += 1; check(!s.isActive, "超时后的复制不会被当成剪切")
s = fresh(); s.beginCut(); files = false; count += 1; check(!s.isActive, "剪贴板里不是文件时不算剪切")
s = fresh(); files = true; s.beginCut(); count += 1; _ = s.isActive; s.clear(); check(!s.isActive, "粘贴一次后结束剪切")
s = fresh(); s.beginCut(); check(s.isWaitingForCopy, "剪贴板没变时会触发重试")
count += 1; check(s.isActive, "第一次写入后剪切有效")
count += 1; check(s.isActive, "剪贴板分两次写入，剪切仍有效")
t += 2; check(s.isActive, "期限过后剪切保持有效"); count += 1; check(!s.isActive, "之后被覆盖则失效")
