// Author: Claude Opus 5.6 High
// Date: 23-December-2026
// PURPOSE: The Mix screen: your message beside the mixed text, what the next click changes, the slider for the rest of
//          the words, the saved mixes, and the board of names.
// SRP/DRY check: Pass - looks only; state is MixModel, the names are TransformBoard, the text box is ExactTextView.
import SwanCore
import SwiftUI

struct MixView: View {   // Stand-in
    @Bindable var model: MixModel
    var body: some View { ExactTextView(text: $model.input).navigationTitle("Mix").task { await model.start() } }
}
