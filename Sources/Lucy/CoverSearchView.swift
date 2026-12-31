import LucyCore
import SwiftUI

struct CoverSearchView: View {
    @Bindable var form: SongForm
    var body: some View {
        VStack {
            Text(form.coverSearchText)
            Button("Cancel") { form.isFindingCover = false }.keyboardShortcut(.cancelAction)
        }
    }
}
