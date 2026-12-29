import SwiftUI

struct ChoiceStrip: View {
    let labels: [String]
    let icons: [String]
    @Binding var selection: Int
    @State private var hovered: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var track

    var body: some View {
        HStack(spacing: 2) {
            ForEach(labels.indices, id: \.self) { i in
                let selected = selection == i
                Button {
                    if !selected { selection = i }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: icons[i]).font(.system(size: 12,weight: .medium))
                            .foregroundStyle(selected ? Brand.link : Brand.muted)
                        Text(labels[i]).lineLimit(1).minimumScaleFactor(0.85)
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(selected ? Color.primary : Color.primary.opacity(hovered == i ? 1 : 0.73))
                    .frame(maxWidth: .infinity).frame(height: 30)
                    .background {
                        if selected {
                            RoundedRectangle(cornerRadius: Brand.Radius.control).fill(Brand.segment)
                                .shadow(color:Color.black.opacity(0.1),radius:3,y:1)
                                .matchedGeometryEffect(id: "selection", in: track)
                        } else if hovered == i {
                            RoundedRectangle(cornerRadius: Brand.Radius.control).fill(Color.primary.opacity(0.07))
                        }
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
                 .onHover { inside in hovered = inside ? i : nil }
                 .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3).background(Color.primary.opacity(0.06),in: RoundedRectangle(cornerRadius: Brand.Radius.panel))
        .overlay(RoundedRectangle(cornerRadius: Brand.Radius.panel).strokeBorder(Color.primary.opacity(0.07)))
        .animation(reduceMotion ? nil : .easeInOut(duration:0.16),value:selection)
    }
}

struct RouteToggle: ToggleStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            Capsule().fill(configuration.isOn ? Brand.blue : Color.secondary.opacity(0.36))
                .frame(width:32,height:18)
                .overlay(alignment:configuration.isOn ? .trailing : .leading) {
                    Circle().fill(Color.white).shadow(color:.black.opacity(0.16),radius:2,y:1)
                        .overlay {
                            if configuration.isOn {
                                Image(systemName:"checkmark").font(.system(size:9,weight:.bold)).foregroundStyle(Brand.blue)
                            }
                        }.padding(2)
                }.animation(reduceMotion ? nil : .easeOut(duration:0.16),value:configuration.isOn)
                .frame(width:42,height:30).contentShape(Rectangle())
        }.buttonStyle(.plain).opacity(enabled ? 1:0.7)
         .accessibilityRepresentation { Toggle(isOn:configuration.$isOn) { configuration.label }.toggleStyle(.switch) }
    }
}
