import SwiftUI

/// Draws an outline written as SVG path data: M, L and C with absolute numbers.
private func outline(_ data: String, in box: CGRect, fitting rect: CGRect) -> Path {
    var path = Path()
    var numbers: [CGFloat] = []
    var command = "M"
    func point(_ index: Int) -> CGPoint { CGPoint(x: numbers[index], y: numbers[index + 1]) }
    for word in data.split(separator: " ") {
        guard let number = Double(word) else {
            command = String(word)
            numbers = []
            continue
        }
        numbers.append(number)
        switch (command, numbers.count) {
        case ("M", 2):
            path.move(to: point(0))
            // More points after a move are lines.
            command = "L"
        case ("L", 2): path.addLine(to: point(0))
        case ("C", 6): path.addCurve(to: point(4), control1: point(0), control2: point(2))
        default: continue
        }
        numbers = []
    }
    let scale = min(rect.width / box.width, rect.height / box.height)
    return path.applying(
        CGAffineTransform(translationX: rect.midX, y: rect.midY).scaledBy(x: scale, y: scale).translatedBy(x: -box.midX, y: -box.midY))
}

/// The Almail AI wordmark, traced from the original logo.
struct Wordmark: View {
    private struct Outline: Shape {
        func path(in rect: CGRect) -> Path { outline(Logo.wordmark, in: Logo.wordmarkBox, fitting: rect) }
    }

    var body: some View {
        Outline()
            .fill(style: FillStyle(eoFill: true))
            .aspectRatio(Logo.wordmarkBox.width / Logo.wordmarkBox.height, contentMode: .fit)
            .environment(\.layoutDirection, .leftToRight)
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: "Almail AI"))
            .accessibilityAddTraits(.isImage)
    }
}

/// The mark: an A folded from two ribbons, with a spark. The same shapes as the app's icon.
struct LogoMark: View {
    private struct Outline: Shape {
        var data: String
        func path(in rect: CGRect) -> Path { outline(data, in: Logo.markBox, fitting: rect) }
    }

    var body: some View {
        ZStack {
            Outline(data: Logo.markLeft)
            Outline(data: Logo.markSpark)
            Outline(data: Logo.markRight)
                .fill(LinearGradient(colors: [Color(red: 0.25, green: 0.80, blue: 0.73), Color(red: 0.004, green: 0.475, blue: 0.435)], startPoint: .top, endPoint: .bottom))
        }
        .aspectRatio(Logo.markBox.width / Logo.markBox.height, contentMode: .fit)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

/// The wordmark is shared with the website.
private enum Logo {
    static let wordmarkBox = CGRect(x: 102, y: 183.7, width: 1942, height: 368)
    static let markBox = CGRect(x: 176, y: 208, width: 672, height: 624)
    static let wordmark = """
        M 1334.4 186.9 C 1322.9 191.1 1315.6 197.6 1310.6 208 C 1306.2 217.2 1306 233.3 1310.2 242.2 C 1317.6 257.9 1332.7 266.7 1350.9 265.8 C \
        1393.1 263.7 1405 207.7 1367.2 188.9 C 1358.7 184.7 1343.2 183.7 1334.4 186.9 M 274.9 189.7 L 268.3 190.1 185.1 357.1 C 139.4 448.9 102 \
        524.5 102 525 C 102 525.6 118.3 525.9 143.2 525.7 L 184.4 525.5 199.6 495 L 214.7 464.5 237.6 464 C 250.2 463.7 289.2 463.7 324.4 464 L \
        388.2 464.5 394.2 478 C 397.4 485.4 403 498 406.5 506 C 410 514 413.4 521.8 413.9 523.3 L 415 526.1 456.5 525.9 C 479.3 525.8 498 525.4 498 \
        525 C 498 523.8 493.3 512.9 476 473.5 C 443.1 398.8 439.3 390.2 428.3 366 C 413.8 334.3 389.3 279.7 373.2 243.5 C 371.3 239.1 365.7 226.9 \
        361 216.4 C 356.2 205.9 351.7 195.8 351 193.8 C 349.7 190.4 349.5 190.2 343.7 189.6 C 337.7 189 287.4 189.1 274.9 189.7 M 504 357.5 L 504 \
        526 540.5 526 L 577 526 576.8 357.8 L 576.5 189.5 540.3 189.2 L 504 189 504 357.5 M 1412.2 357.2 L 1412.5 525.5 1447.5 525.5 L 1482.5 525.5 \
        1482.5 357.5 L 1482.5 189.5 1447.2 189.2 L 1412 189 1412.2 357.2 M 1733.7 189.7 L 1728.8 190.1 1725 198.3 C 1721.7 205.6 1713.5 222.7 1692.2 \
        267 C 1688.7 274.4 1679.3 294 1671.5 310.5 C 1663.6 327 1649.7 356.3 1640.5 375.5 C 1621 416.3 1619.6 419.2 1599.7 461.5 C 1591.5 479.1 \
        1581.4 500.5 1577.4 509 L 1570.1 524.5 1574.3 525.1 C 1576.6 525.4 1595 525.6 1615.2 525.6 L 1652 525.5 1659.6 509.5 C 1663.8 500.7 1670.1 \
        487.2 1673.8 479.5 C 1677.4 471.8 1680.7 464.9 1681.3 464.2 C 1682.1 463.3 1699.8 463 1766.4 463.2 L 1850.5 463.5 1863.6 494 C 1875.9 522.8 \
        1876.8 524.5 1879.6 525.1 C 1886.1 526.5 1959 526.1 1959 524.6 C 1959 523 1950.9 503.4 1940.7 480.5 C 1936.6 471.2 1930.7 457.9 1927.7 451 C \
        1922.3 438.6 1901.9 392.7 1884 353 C 1861.3 302.4 1840.2 255.2 1833.8 240.5 C 1830 231.8 1826.5 224.1 1826.1 223.5 C 1825.7 223 1823.6 218.5 \
        1821.5 213.6 C 1819.4 208.7 1816.3 201.4 1814.5 197.5 L 1811.2 190.3 1805.8 189.7 C 1800.3 189 1742.3 189.1 1733.7 189.7 M 1968.5 190.3 C \
        1968.2 190.9 1968.1 266.7 1968.2 358.5 L 1968.5 525.5 2006.3 525.8 L 2044 526 2043.8 357.8 L 2043.5 189.5 2006.2 189.3 C 1977.1 189.1 1968.8 \
        189.3 1968.5 190.3 M 297.7 294.6 C 292.9 304.5 279.8 331.2 268.6 354 L 248.2 395.5 276.2 395.8 C 291.6 395.9 316.5 395.9 331.5 395.8 L 358.9 \
        395.5 351.9 379.5 C 348 370.7 342 357 338.5 349 C 327.1 322.7 313.4 291.6 309.9 284.1 L 306.5 276.7 297.7 294.6 M 1766.1 281.8 C 1759.1 296 \
        1716.4 387.4 1713.3 394.8 C 1712.9 395.7 1724 396 1766.9 396 C 1796.7 396 1821 395.7 1821 395.4 C 1821 394.1 1769.8 278.4 1768.7 277.4 C \
        1768.5 277.2 1767.3 279.2 1766.1 281.8 M 1136 288.6 C 1081.6 295.5 1041.9 327.9 1036.4 369.6 L 1035.8 374.8 1053.6 375.1 C 1063.5 375.3 \
        1076.9 375.4 1083.5 375.2 L 1095.6 374.8 1096.9 370.7 C 1100.9 357.7 1112.6 348 1130.7 342.8 C 1141.2 339.7 1170.6 339.4 1181 342.3 C 1202.7 \
        348.3 1211.4 357.8 1211.5 375.5 L 1211.5 385.4 1207.5 386.6 C 1204.7 387.5 1192.6 387.9 1167.5 387.9 C 1126.4 388 1114.7 388.8 1096.5 392.5 \
        C 1048.4 402.2 1024.1 432.5 1032.5 472.5 C 1044.8 531.4 1139.4 551.7 1201.6 508.9 C 1209.7 503.3 1210 503.2 1210 506.3 C 1210 509 1213.3 \
        520.9 1214.9 523.9 C 1216.1 526 1216.4 526 1248 526 L 1280 526 1280 506.8 C 1280.3 378.3 1280.2 365.4 1278.7 357.9 C 1273.2 330.5 1255.3 \
        310.5 1225 298 C 1202.3 288.6 1165.9 284.7 1136 288.6 M 735 291.1 C 718.4 293.2 701.3 300.4 688.8 310.5 L 682.2 315.8 680.3 306.2 L 678.4 \
        296.5 644.7 296.2 L 611 296 611.2 410.7 L 611.5 525.5 647.3 525.8 L 683 526 683 460.3 C 683 422 683.4 392 684 388.5 C 686.2 375.2 693.5 \
        365.5 705.9 359.6 C 715.6 355 735.1 354.9 744.8 359.4 C 752.5 363 759 369.8 762.2 377.8 L 764.5 383.5 765 454.5 L 765.5 525.5 802 525.5 L \
        838.5 525.5 839 456 L 839.5 386.5 841.8 380.8 C 848.1 365.2 863.7 356.1 884 355.9 C 905.2 355.8 918.1 364 924.4 381.5 C 925.1 383.5 925.6 \
        408.2 926 455 L 926.5 525.5 963.3 525.8 L 1000 526 1000 448.8 C 1000 385.7 999.7 369.8 998.5 362.5 C 992.7 326.7 970.3 303.3 932.2 293.3 C \
        920.5 290.2 892.2 289.5 879 291.9 C 857.5 295.8 839.8 304.4 822.9 319.2 L 816.2 325 814.4 322.3 C 799.1 298.6 768.7 286.7 735 291.1 M 1312.2 \
        408.8 L 1312.5 525.5 1346.8 525.7 L 1381 525.9 1381.1 519.2 C 1381.7 491.1 1381.8 351.1 1381.3 324.8 L 1380.7 292 1346.4 292 L 1312 292 \
        1312.2 408.8 M 1126.3 430.1 C 1108.2 433.1 1098 442.7 1098 456.8 C 1098 472.4 1113.4 482 1138.5 482 C 1174.5 482 1203 462 1209.5 432.3 L \
        1210.2 429 1170.8 429.1 C 1149.2 429.2 1129.2 429.6 1126.3 430.1
        """
    static let markLeft = """
        M 394.8 317.4 C 396.5 332.8 401.3 347.7 408.8 361.3 L 499.4 524.3 L 355.9 782.6 C 330.2 828.9 271.7 845.6 225.4 819.9 C 179.1 794.2 \
        162.4 735.7 188.1 689.4
        """
    static let markRight = """
        M 428.1 350.6 C 402.4 304.3 419.1 245.8 465.4 220.1 C 511.7 194.4 570.2 211.1 595.9 257.4 L 835.9 689.4 C 861.6 735.7 844.9 794.2 \
        798.6 819.9 C 752.3 845.6 693.8 828.9 668.1 782.6
        """
    static let markSpark = """
        M 512 638 C 521.2 702.4 539.6 720.8 604 730 C 539.6 739.2 521.2 757.6 512 822 C 502.8 757.6 484.4 739.2 420 730 C 484.4 720.8 502.8 \
        702.4 512 638
        """
}
