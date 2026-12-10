import Foundation














struct ListSearchState: Equatable {


    var typed: String = ""


    var committed: String { typed }


    var isFiltering: Bool {
        !typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }


    mutating func submit() {}


    mutating func clear() {
        typed = ""
    }
}
