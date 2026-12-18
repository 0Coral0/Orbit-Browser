import UIKit

/// Orbit's floating toolbar on iPhone. On iOS 26 and later it is a real Liquid Glass surface (UIGlassEffect) that
/// the page scrolls underneath; earlier versions get a system blur. Buttons: back, address pill, planets, menu.
final class GlassBar: UIView {
    var onTap: ((String) -> Void)?

    private let effectView = UIVisualEffectView()
    private let back = UIButton(type: .system)
    private let pill = UIButton(type: .system)
    private let planets = UIButton(type: .system)
    private let menu = UIButton(type: .system)
    private let lockIcon = UIImageView()
    private let hostLabel = UILabel()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let countLabel = UILabel()
    private var mist = UIColor.label
    private var tint = UIColor.systemOrange
    private var flashWork: DispatchWorkItem?
    private var lastHost = ""

    override init(frame: CGRect) { super.init(frame: frame); build() }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private func build() {
        effectView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(effectView)
        NSLayoutConstraint.activate([
            effectView.leadingAnchor.constraint(equalTo: leadingAnchor),
            effectView.trailingAnchor.constraint(equalTo: trailingAnchor),
            effectView.topAnchor.constraint(equalTo: topAnchor),
            effectView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
        applyEffect()
        effectView.layer.cornerRadius = 28
        effectView.layer.cornerCurve = .continuous
        effectView.clipsToBounds = true

        func symbol(_ b: UIButton, _ name: String, _ action: String) {
            b.setImage(UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .medium)), for: .normal)
            b.addAction(UIAction { [weak self] _ in self?.onTap?(action) }, for: .touchUpInside)
            b.widthAnchor.constraint(equalToConstant: 44).isActive = true
            b.accessibilityLabel = action
        }
        symbol(back, "chevron.left", "back")
        symbol(menu, "ellipsis", "menu")

        // planets button: a small rounded square with the number of open planets, like a tab counter
        planets.addAction(UIAction { [weak self] _ in self?.onTap?("planets") }, for: .touchUpInside)
        planets.widthAnchor.constraint(equalToConstant: 44).isActive = true
        planets.accessibilityLabel = "planets"
        countLabel.translatesAutoresizingMaskIntoConstraints = false
        countLabel.font = .systemFont(ofSize: 12, weight: .bold)
        countLabel.textAlignment = .center
        countLabel.layer.borderWidth = 1.8
        countLabel.layer.cornerRadius = 7
        countLabel.layer.cornerCurve = .continuous
        countLabel.isUserInteractionEnabled = false
        planets.addSubview(countLabel)
        NSLayoutConstraint.activate([
            countLabel.centerXAnchor.constraint(equalTo: planets.centerXAnchor),
            countLabel.centerYAnchor.constraint(equalTo: planets.centerYAnchor),
            countLabel.widthAnchor.constraint(equalToConstant: 24),
            countLabel.heightAnchor.constraint(equalToConstant: 24)
        ])

        // address pill
        pill.backgroundColor = UIColor.label.withAlphaComponent(0.07)
        pill.layer.cornerRadius = 20
        pill.layer.cornerCurve = .continuous
        pill.addAction(UIAction { [weak self] _ in self?.onTap?("pill") }, for: .touchUpInside)
        pill.accessibilityLabel = "address"
        lockIcon.contentMode = .scaleAspectFit
        lockIcon.setContentHuggingPriority(.required, for: .horizontal)
        lockIcon.widthAnchor.constraint(equalToConstant: 14).isActive = true
        hostLabel.font = .systemFont(ofSize: 15, weight: .regular)
        hostLabel.lineBreakMode = .byTruncatingTail
        spinner.hidesWhenStopped = true
        let inner = UIStackView(arrangedSubviews: [lockIcon, hostLabel, spinner])
        inner.axis = .horizontal
        inner.spacing = 8
        inner.alignment = .center
        inner.isUserInteractionEnabled = false
        inner.translatesAutoresizingMaskIntoConstraints = false
        pill.addSubview(inner)
        NSLayoutConstraint.activate([
            inner.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: 14),
            inner.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -12),
            inner.centerYAnchor.constraint(equalTo: pill.centerYAnchor)
        ])
        pill.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let stack = UIStackView(arrangedSubviews: [back, pill, planets, menu])
        stack.axis = .horizontal
        stack.spacing = 4
        stack.alignment = .fill
        stack.translatesAutoresizingMaskIntoConstraints = false
        effectView.contentView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: effectView.contentView.leadingAnchor, constant: 8),
            stack.trailingAnchor.constraint(equalTo: effectView.contentView.trailingAnchor, constant: -8),
            stack.topAnchor.constraint(equalTo: effectView.contentView.topAnchor, constant: 8),
            stack.bottomAnchor.constraint(equalTo: effectView.contentView.bottomAnchor, constant: -8)
        ])
        apply(["host": "", "count": 1, "canBack": false])
        restyle()
    }

    /// Liquid Glass on iOS 26+, a system blur before that. The glass is lightly tinted with Orbit's accent so it
    /// stays clear and reads as glass rather than a coloured panel.
    private func applyEffect() {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            let glass = UIGlassEffect()
            glass.isInteractive = true
            glass.tintColor = tint.withAlphaComponent(0.10)
            effectView.effect = glass
            return
        }
        #endif
        effectView.effect = UIBlurEffect(style: .systemThinMaterial)
    }

    private func restyle() {
        [back, planets, menu].forEach { $0.tintColor = mist }
        countLabel.textColor = mist
        countLabel.layer.borderColor = mist.cgColor
        lockIcon.tintColor = mist.withAlphaComponent(0.6)
        spinner.color = tint
        pill.backgroundColor = mist.withAlphaComponent(0.08)
    }

    func theme(mist: UIColor, tint: UIColor) {
        self.mist = mist
        self.tint = tint
        applyEffect()
        restyle()
        renderHost(lastHost, flash: false)
    }

    private func renderHost(_ host: String, flash: Bool) {
        hostLabel.text = host.isEmpty ? "Search or enter address" : host
        hostLabel.textColor = flash ? tint : (host.isEmpty ? mist.withAlphaComponent(0.6) : mist)
        hostLabel.font = .systemFont(ofSize: 15, weight: host.isEmpty ? .regular : .semibold)
    }

    /// state sent from the Orbit UI: host, loading, canBack, count, saved, secure
    func apply(_ v: [String: Any]) {
        lastHost = v["host"] as? String ?? ""
        flashWork?.cancel()
        renderHost(lastHost, flash: false)
        lockIcon.image = UIImage(systemName: (v["secure"] as? Bool ?? false) ? "lock.fill" : "globe")
        if v["loading"] as? Bool ?? false { spinner.startAnimating() } else { spinner.stopAnimating() }
        let count = v["count"] as? Int ?? 1
        back.isEnabled = (v["canBack"] as? Bool ?? false) || count > 1
        countLabel.text = "\(count)"
    }

    /// a short message in the pill, like "Saved" or "Sent to your other devices"
    func flash(_ text: String) {
        flashWork?.cancel()
        hostLabel.text = text
        hostLabel.textColor = tint
        hostLabel.font = .systemFont(ofSize: 15, weight: .semibold)
        let work = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            self.renderHost(self.lastHost, flash: false)
        }
        flashWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4, execute: work)
    }
}
