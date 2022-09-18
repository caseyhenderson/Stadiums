//
//  VisitedBadgeBackground.swift
//  Stadiums
//
//  Created by Casey Henderson on 21/07/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
//

import SwiftUI

struct VisitedBadgeBackground: View {
       var body: some View {
            GeometryReader { geometry in
                Path { path in
                    var width: CGFloat = min(geometry.size.width, geometry.size.height)
                    let height = width
                    let xScale: CGFloat = 0.832
                    let xOffset = (width * (1.0 - xScale)) / 2.0
                    width *= xScale
                    path.move(
                        to: CGPoint(
                            x: xOffset + width * 0.95,
                            y: height * (0.20 + ShapeParameters.adjustment)
                        )
                    )
                    
                    ShapeParameters.points.forEach {
                        path.addLine(
                            to: CGPoint(
                                x: xOffset + width * $0.useWidth.0 * $0.xFactors.0,
                                y: height * $0.useHeight.0 * $0.yFactors.0
                            )
                        )
                        
                        path.addQuadCurve(
                            to: CGPoint(
                                x: xOffset + width * $0.useWidth.1 * $0.xFactors.1,
                                y: height * $0.useHeight.1 * $0.yFactors.1
                            ),
                            control: CGPoint(
                                x: xOffset + width * $0.useWidth.2 * $0.xFactors.2,
                                y: height * $0.useHeight.2 * $0.yFactors.2
                            )
                        )
                    }
                }
                .fill(LinearGradient(
                    gradient: Gradient(
                        colors: [Self.gradientStart, Self.gradientEnd]),
                        startPoint: UnitPoint(x: 0.5, y: 0),
                        endPoint: UnitPoint(x: 0.5, y: 0.6)))
                .aspectRatio(1, contentMode: .fit)
            }
        }
    static let gradientStart = Color(red: 10.0 / 255, green: 150.0 / 255, blue: 150.0 / 255)
    static let gradientEnd = Color(red: 20.0 / 255, green: 222.0 / 255, blue: 250.0 / 255)
    }



struct VisitedBadgeBackground_Previews: PreviewProvider {
    static var previews: some View {
        VisitedBadgeBackground()
    }
}
