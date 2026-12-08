//
//  InsetGroupTableViewCell.swift
//  AltStore
//
//  Created by Riley Testut on 8/31/19.
//  Copyright © 2019 Riley Testut. All rights reserved.
//

@preconcurrency import UIKit

extension InsetGroupTableViewCell
{
    @objc enum Style: Int
    {
        case single
        case top
        case middle
        case bottom
    }
}

class InsetGroupTableViewCell: UITableViewCell
{
#if !TARGET_INTERFACE_BUILDER
    @IBInspectable var style: Style = .single {
        didSet {
            self.update()
        }
    }
#else
    @IBInspectable var style: Int = 0
#endif
    
    @IBInspectable var isSelectable: Bool = false
    
    private let separatorView = UIView()
    private let insetView = UIView()
    private let glassEffectView = UIVisualEffectView(effect: UIBlurEffect(style: .systemMaterialDark))
    
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?)
    {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        self.setup()
    }
    
    required init?(coder: NSCoder)
    {
        super.init(coder: coder)
    }

    override func awakeFromNib()
    {
        super.awakeFromNib()
        self.setup()
    }
    
    private func setup()
    {
        self.selectionStyle = .none
        
        self.separatorView.translatesAutoresizingMaskIntoConstraints = false
        self.separatorView.backgroundColor = UIColor.white.withAlphaComponent(0.07)
        self.addSubview(self.separatorView)
        
        self.insetView.layer.masksToBounds = true
        self.insetView.layer.cornerRadius = 18
        self.insetView.layer.cornerCurve = .continuous
        self.glassEffectView.translatesAutoresizingMaskIntoConstraints = false
        self.glassEffectView.isUserInteractionEnabled = false
        // A subtle translucent tint keeps the glass treatment visibly distinct
        // even when the table background behind the blur is nearly black.
        self.glassEffectView.contentView.backgroundColor = UIColor.white.withAlphaComponent(0.075)
        self.insetView.addSubview(self.glassEffectView)
        NSLayoutConstraint.activate([
            self.glassEffectView.leadingAnchor.constraint(equalTo: self.insetView.leadingAnchor),
            self.glassEffectView.trailingAnchor.constraint(equalTo: self.insetView.trailingAnchor),
            self.glassEffectView.topAnchor.constraint(equalTo: self.insetView.topAnchor),
            self.glassEffectView.bottomAnchor.constraint(equalTo: self.insetView.bottomAnchor)
        ])
        NotificationCenter.default.addObserver(self, selector: #selector(liquidGlassPreferenceChanged), name: Notification.Name("SideStoreThemeDidChangeNotification"), object: nil)
        self.insetView.layer.borderWidth = 1
        self.insetView.layer.borderColor = UIColor(red: 0.95, green: 0.08, blue: 0.19, alpha: 0.16).cgColor
        
        // Get the preferred background color from Interface Builder if set.
        if let bgColor = self.backgroundColor, bgColor != .clear {
            self.insetView.backgroundColor = UIColor(red: 0.085, green: 0.085, blue: 0.10, alpha: 1)
        } else {
            self.insetView.backgroundColor = UIColor(red: 0.085, green: 0.085, blue: 0.10, alpha: 1)
        }
        self.backgroundColor = nil
        
        self.addSubview(self.insetView, pinningEdgesWith: UIEdgeInsets(top: 0, left: 15, bottom: 0, right: 15))
        self.sendSubviewToBack(self.insetView)
        
        NSLayoutConstraint.activate([self.separatorView.leadingAnchor.constraint(equalTo: self.leadingAnchor, constant: 30),
                                     self.separatorView.trailingAnchor.constraint(equalTo: self.trailingAnchor, constant: -30),
                                     self.separatorView.bottomAnchor.constraint(equalTo: self.bottomAnchor),
                                     self.separatorView.heightAnchor.constraint(equalToConstant: 1)])
        
        self.update()
    }
    
    override func setSelected(_ selected: Bool, animated: Bool)
    {
        super.setSelected(selected, animated: animated)
        
        if animated
        {
            UIView.animate(withDuration: 0.4) {
                self.update()
            }
        }
        else
        {
            self.update()
        }
    }
    
    override func setHighlighted(_ highlighted: Bool, animated: Bool)
    {
        super.setHighlighted(highlighted, animated: animated)
        
        if animated
        {
            UIView.animate(withDuration: 0.4) {
                self.update()
            }
        }
        else
        {
            self.update()
        }
    }
}

private extension InsetGroupTableViewCell
{
    @objc func liquidGlassPreferenceChanged()
    {
        self.update()
    }

    func update()
    {
        switch self.style
        {
        case .single:
            self.insetView.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner, .layerMinXMaxYCorner, .layerMaxXMaxYCorner]
            self.separatorView.isHidden = true
            
        case .top:
            self.insetView.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
            self.separatorView.isHidden = false
            
        case .middle:
            self.insetView.layer.maskedCorners = []
            self.separatorView.isHidden = false
            
        case .bottom:
            self.insetView.layer.maskedCorners = [.layerMinXMaxYCorner, .layerMaxXMaxYCorner]
            self.separatorView.isHidden = true
        }
        
        let liquidGlassEnabled = ThemeManager.shared.isLiquidGlassEnabled
        self.glassEffectView.isHidden = !liquidGlassEnabled
        self.glassEffectView.alpha = liquidGlassEnabled ? 1 : 0
        if liquidGlassEnabled {
            self.insetView.backgroundColor = UIColor(red: 0.12, green: 0.12, blue: 0.14, alpha: 0.42)
            self.insetView.layer.borderColor = UIColor.white.withAlphaComponent(0.13).cgColor
        } else if self.isSelectable && (self.isHighlighted || self.isSelected) {
            self.insetView.backgroundColor = UIColor(red: 0.20, green: 0.055, blue: 0.075, alpha: 1)
            self.insetView.layer.borderColor = UIColor(red: 0.95, green: 0.08, blue: 0.19, alpha: 0.16).cgColor
        } else {
            self.insetView.backgroundColor = UIColor(red: 0.085, green: 0.085, blue: 0.10, alpha: 1)
            self.insetView.layer.borderColor = UIColor(red: 0.95, green: 0.08, blue: 0.19, alpha: 0.16).cgColor
        }
    }
}
