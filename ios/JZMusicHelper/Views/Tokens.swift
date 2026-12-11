import SwiftUI










enum Tokens {



    enum Palette {

        static let paper = Color("Paper")

        static let paperElevated = Color("PaperElevated")

        static let splashPaper = Color("LaunchPaper")

        static let splashInk = Color("LaunchInk")

        static let vermilion = Color("AccentColor")
    }



    enum Spacing {
        static let xxs: CGFloat = 4
        static let xs: CGFloat = 8
        static let s: CGFloat = 12
        static let m: CGFloat = 16
        static let l: CGFloat = 24
        static let xl: CGFloat = 28
        static let xxl: CGFloat = 32

        static let pageMargin: CGFloat = 16

        static let minTapTarget: CGFloat = 44
    }



    enum Radius {
        static let artworkSmall: CGFloat = 8
        static let card: CGFloat = 12
        static let artworkLarge: CGFloat = 16
        static let playerArtwork: CGFloat = 20
        static let sheet: CGFloat = 20
    }



    enum Size {
        static let songRowArtwork: CGFloat = 52
        static let songRowHeight: CGFloat = 72
        static let miniPlayerHeight: CGFloat = 56
        static let playButton: CGFloat = 56
        static let transportButton: CGFloat = 52
    }



    enum Motion {

        static let coverToggle = Animation.spring(response: 0.42, dampingFraction: 0.86)

        static let panelSwap = Animation.spring(response: 0.34, dampingFraction: 0.90)

        static let lyricAdvance = Animation.spring(response: 0.28, dampingFraction: 1.0)

        static let favorite = Animation.bouncy(duration: 0.26)

        static let stateChange = Animation.snappy(duration: 0.26)


        static let listLocate = Animation.smooth(duration: LocateGlide.durationSeconds)

        static let perCharacterSeconds: Double = 0.14









        static let tabSwitch = Animation.spring(response: 0.33, dampingFraction: 0.88)

        static let tabContent = Animation.spring(response: 0.26, dampingFraction: 0.94)

        static let pressDown = Animation.spring(response: 0.14, dampingFraction: 0.86)

        static let pressUp = Animation.spring(response: 0.30, dampingFraction: 0.70)

        static let micPress = Animation.spring(response: 0.26, dampingFraction: 0.60)

        static let resultIn = Animation.spring(response: 0.42, dampingFraction: 0.86)

        static let textSwap = Animation.easeOut(duration: 0.18)

        static let miniPlayer = Animation.spring(response: 0.34, dampingFraction: 0.86)

        static let stagePop = Animation.spring(response: 0.34, dampingFraction: 0.62)






        static let pageSwap = Animation.easeInOut(duration: SlideSwitchMetrics.duration)
    }
}









enum SlideSwitchMetrics {

    static let duration: Double = 0.26
}





enum FontRole {
    static let pageTitle = Font.largeTitle.weight(.bold)
    static let sectionTitle = Font.title3.weight(.semibold)
    static let songTitle = Font.body
    static let songSubtitle = Font.subheadline
    static let metadata = Font.footnote
    static let navInline = Font.headline
    static let playerTitle = Font.title.weight(.bold)
    static let playerArtist = Font.title3.weight(.medium)
    static let lyricCurrent = Font.title2.weight(.bold)
    static let lyricOther = Font.body
    static let button = Font.body.weight(.semibold)
}



extension View {

    func minimumTapTarget() -> some View {
        frame(minWidth: Tokens.Spacing.minTapTarget,
              minHeight: Tokens.Spacing.minTapTarget)
            .contentShape(Rectangle())
    }
}
