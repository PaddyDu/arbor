import AppKit

/// Explorer's "Copying 12 items to Documents" dialog. Appears only when an operation takes a while.
final class ProgressWindowController: NSWindowController {
    private let progress: OperationProgress?
    private let titleLabel = NSTextField.label("", size: 13, weight: .semibold)
    let detailLabel = NSTextField.label("", size: 11, color: .secondaryLabelColor)
    let cancelButton = NSButton(title: String(localized: "Cancel"), target: nil, action: nil)
    private let bar = NSProgressIndicator()
    private var timer: Timer?
    private var pendingShow: DispatchWorkItem?
    private var finished = false

    init(title: String, progress: OperationProgress?) {
        self.progress = progress
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 440, height: 120),
            styleMask: [.titled],
            backing: .buffered,
            defer: true
        )
        panel.title = "Arbor"
        panel.isReleasedWhenClosed = false
        super.init(window: panel)

        titleLabel.stringValue = title
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        detailLabel.lineBreakMode = .byTruncatingMiddle
        detailLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        detailLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)

        bar.translatesAutoresizingMaskIntoConstraints = false
        bar.isIndeterminate = progress?.isIndeterminate ?? true
        bar.minValue = 0
        bar.maxValue = Double(max(progress?.total ?? 1, 1))
        bar.style = .bar

        cancelButton.target = self
        cancelButton.action = #selector(cancelPressed)
        cancelButton.translatesAutoresizingMaskIntoConstraints = false
        cancelButton.keyEquivalent = "\u{1b}"
        cancelButton.isHidden = progress == nil
        cancelButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        cancelButton.setContentHuggingPriority(.required, for: .horizontal)

        panel.contentMinSize = NSSize(width: 440, height: 100)
        panel.contentMaxSize = NSSize(width: 440, height: 300)

        let content = NSView(frame: NSRect(x: 0, y: 0, width: 440, height: 120))
        [titleLabel, detailLabel, bar, cancelButton].forEach(content.addSubview)
        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: content.topAnchor, constant: 18),
            titleLabel.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 20),
            titleLabel.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -20),
            bar.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 12),
            bar.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),
            cancelButton.topAnchor.constraint(equalTo: bar.bottomAnchor, constant: 10),
            cancelButton.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),
            cancelButton.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -14),
            detailLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            detailLabel.trailingAnchor.constraint(equalTo: cancelButton.leadingAnchor, constant: -12),
            detailLabel.centerYAnchor.constraint(equalTo: cancelButton.centerYAnchor),
            detailLabel.topAnchor.constraint(greaterThanOrEqualTo: bar.bottomAnchor, constant: 8),
            detailLabel.bottomAnchor.constraint(lessThanOrEqualTo: content.bottomAnchor, constant: -14),
        ])
        panel.contentView = content
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func scheduleShow(after delay: TimeInterval, over parent: NSWindow?) {
        let work = DispatchWorkItem { [weak self, weak parent] in
            guard let self, !self.finished, let window = self.window else { return }
            if let parent {
                let frame = parent.frame
                window.setFrameOrigin(NSPoint(x: frame.midX - window.frame.width / 2, y: frame.midY - window.frame.height / 2))
            } else {
                window.center()
            }
            self.showWindow(nil)
            self.bar.startAnimation(nil)
            self.timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in self?.refresh() }
            self.refresh()
        }
        pendingShow = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    func refresh() {
        guard let progress else { return }
        let snapshot = progress.snapshot
        if bar.isIndeterminate != snapshot.indeterminate {
            bar.isIndeterminate = snapshot.indeterminate
            if snapshot.indeterminate {
                bar.startAnimation(nil)
            } else {
                bar.stopAnimation(nil)
            }
        }
        if !snapshot.indeterminate {
            if snapshot.totalBytes > 0 {
                bar.maxValue = Double(snapshot.totalBytes)
                bar.doubleValue = Double(min(snapshot.completedBytes, snapshot.totalBytes))
            } else {
                bar.maxValue = Double(max(snapshot.total, 1))
                bar.doubleValue = Double(snapshot.completed)
            }
        }
        guard !progress.isCancelled else { return }
        if let override = snapshot.statusOverride {
            detailLabel.stringValue = override
            return
        }
        if snapshot.indeterminate {
            detailLabel.stringValue = snapshot.currentName
            return
        }
        if snapshot.totalBytes > 0 {
            let byteSummary = "\(Format.bytes(min(snapshot.completedBytes, snapshot.totalBytes))) / \(Format.bytes(snapshot.totalBytes))"
            detailLabel.stringValue = snapshot.currentName.isEmpty
                ? byteSummary
                : "\(byteSummary) — \(snapshot.currentName)"
            return
        }
        detailLabel.stringValue = snapshot.currentName.isEmpty
            ? String(localized: "\(snapshot.completed) of \(snapshot.total)")
            : String(localized: "\(snapshot.completed + 1) of \(snapshot.total): \(snapshot.currentName)")
    }

    @objc func cancelPressed() {
        progress?.cancel()
        cancelButton.isEnabled = false
        detailLabel.stringValue = String(localized: "Cancelling…")
    }

    func finish() {
        finished = true
        pendingShow?.cancel()
        timer?.invalidate()
        timer = nil
        close()
    }
}
