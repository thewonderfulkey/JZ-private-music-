import UIKit









enum Haptics {


    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let medium = UIImpactFeedbackGenerator(style: .medium)
    private static let selection = UISelectionFeedbackGenerator()
    private static let notification = UINotificationFeedbackGenerator()




    static func playbackToggle() {
        light.impactOccurred()
    }


    static func trackChange() {
        light.impactOccurred()
    }


    static func scrubTick() {
        selection.selectionChanged()
    }


    static func favorite() {
        light.impactOccurred()
    }


    static func lyricSeek() {
        light.impactOccurred()
    }


    static func refresh() {
        light.impactOccurred()
    }






    static func tabChanged() {
        selection.selectionChanged()
    }


    static func listeningStart() {
        medium.impactOccurred()
    }




    static func success() {
        notification.notificationOccurred(.success)
    }


    static func warning() {
        notification.notificationOccurred(.warning)
    }


    static func error() {
        notification.notificationOccurred(.error)
    }




    static func prepare() {
        light.prepare()
        medium.prepare()
        selection.prepare()
    }
}

