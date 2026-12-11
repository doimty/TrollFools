//
//  OptionCell.swift
//  TrollFools
//
//  Created by 82Flex on 2024/10/30.
//

import SwiftUI

struct OptionCell: View {
    let option: Option
    let detachCount: Int

    var iconName: String {
        if #available(iOS 16, *) {
            option == .attach ? "syringe" : "folder.badge.gear"
        } else {
            option == .attach ? "tray.and.arrow.down" : "folder.badge.gear"
        }
    }

    var tintColor: Color {
        option == .attach ? Color(.systemGreen) : .accentColor
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Image(systemName: iconName)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 32, height: 32)
                    .foregroundColor(tintColor)
                    .padding(.all, 40)
                    .accessibilityHidden(true)
            }
            .background(
                tintColor
                    .opacity(0.1)
                    .clipShape(RoundedRectangle(
                        cornerRadius: OneUICorner.tile,
                        style: .continuous
                    ))
            )

            HStack {
                Text(option == .attach
                    ? NSLocalizedString("Inject", comment: "")
                    : NSLocalizedString("Manage", comment: ""))
                    .font(.headline)
                    .foregroundColor(tintColor)
                    .padding(.vertical, 12)
                    .accessibilityHidden(true)

                if option == .detach, detachCount > 0 {
                    Text("\(min(detachCount, 99))")
                        .font(.footnote.weight(.semibold))
                        .foregroundColor(tintColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(tintColor.opacity(0.12)))
                        .accessibilityHidden(true)
                }
            }
        }
    }
}
