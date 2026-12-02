import AppKit
import SwiftUI

enum PlaybackTypeface {
    static let system = "System"

    static func font(_ family: String, size: CGFloat, bold: Bool = false) -> Font {
        let manager = NSFontManager.shared
        guard family != system,
              let font = manager.font(withFamily: family, traits: bold ? .boldFontMask : [],
                                      weight: bold ? 9 : 5, size: size)
                ?? manager.font(withFamily: family, traits: [], weight: 5, size: size) else {
            return .system(size: size, weight: bold ? .bold : .regular)
        }
        return .custom(font.fontName, size: size)
    }
}

struct PlaybackFontPicker: View {
    @Binding var selection: String
    @State private var search = ""
    @State private var families: [String] = []

    var body: some View {
        DisclosureGroup {
            TextField("Search fonts", text: $search)
                .textFieldStyle(.roundedBorder)
                .padding(.top, 6)
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(options, id: \.self) { family in
                        Button {
                            selection = family
                        } label: {
                            HStack {
                                Text(verbatim: family)
                                    .font(PlaybackTypeface.font(family, size: 13))
                                    .lineLimit(1)
                                Spacer()
                                if selection == family {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(Color.accentColor)
                                        .accessibilityHidden(true)
                                }
                            }
                            .padding(.vertical, 5)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selection == family ? .isSelected : [])
                    }
                    if options.isEmpty {
                        Text("No matching fonts").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 3)
            }
            .frame(height: 148)
        } label: {
            LabeledContent("Lyrics & Desktop Font", value: selection)
        }
        .onAppear {
            families = NSFontManager.shared.availableFontFamilies.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        }
    }

    private var options: [String] {
        ([PlaybackTypeface.system] + families.filter { $0 != PlaybackTypeface.system })
            .filter { search.isEmpty || $0.localizedStandardContains(search) }
    }
}
