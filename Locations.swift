import SwiftUI

extension VPNNode {
    var flag:String {String(String.UnicodeScalarView(code.unicodeScalars.compactMap{UnicodeScalar(127397+$0.value)}))}
}

@MainActor extension Engine {
    func locationDetail(_ key:String)->String {
        if let n=destinations.node(key) {
            if key.hasPrefix("city:") {
                let count=destinations.groups[key]?.count ?? 0
                return n.country+" · "+count.formatted()+(count==1 ? " server":" servers")
            }
            if let list=destinations.children[key] {
                let count=destinations.groups[key]?.count ?? 0
                let place=list.count==1 ? n.city:"\(list.count) cities"
                return place+" · "+count.formatted()+(count==1 ? " server":" servers")
            }
            return n.id.uppercased()+" · "+String(n.load)+"% load"
        }
        return key=="auto" ? "United States":key.uppercased()
    }
    func chooseLocation(_ key:String) {
        guard !busy && !active else {return}
        profile=key
    }
    func reconnectTo(_ key:String) async {
        guard active && !busy else {return}
        stop()
        chooseLocation(key)
        await test()
        if canStart {await start()}
    }
}

struct Locations:View {
    @ObservedObject var e:Engine
    var compact=false
    var full=false
    var onSelect:(()->Void)?
    @State private var query=""
    @State private var section=0
    @State private var stack=[String]()
    @State private var hover:String?
    @State private var pending:String?
    @State private var region=""
    @FocusState private var focused:Bool
    private let regions=["":"Worldwide","150":"Europe","019":"Americas","142":"Asia","002":"Africa","009":"Oceania"]
    private var index:Destinations {e.destinations}
    private var term:String {query.trimmingCharacters(in:.whitespacesAndNewlines)}
    private var suggested:[String] {
        var seen=Set<String>()
        return (["auto"]+e.favorites+e.recents+["country:ES","country:GB","country:FR","country:DE","country:JP","country:CA","country:NL"]).filter{
            seen.insert($0).inserted && ($0=="auto" || index.node($0) != nil)
        }
    }
    private var rows:[String] {
        let q=term.replacingOccurrences(of:"#",with:"").trimmingCharacters(in:.whitespaces)
        if !term.isEmpty {
            let match:(String)->Bool={ $0.range(of:q,options:[.caseInsensitive,.diacriticInsensitive]) != nil }
            let countries=index.countries.filter{key in
                guard let n=index.node(key) else {return false}
                return match(n.country) || n.code==q.uppercased() || (key=="auto" && match("Fastest US")) || (n.code=="GB" && q.lowercased()=="uk")
            }
            let cities=index.cities.filter{match(index.node($0)?.city ?? "")}
            let token=q.lowercased().replacingOccurrences(of:" ",with:"")
            let numeric=token.allSatisfy{$0.isNumber}
            let servers=token.contains(where:{$0.isNumber}) ? index.byID.keys.filter{
                numeric ? $0.dropFirst(2).hasPrefix(token):$0.hasPrefix(token)
            }.sorted():[]
            let matches=countries+cities+servers
            return matches.sorted { priority($0,q) < priority($1,q) }
        }
        if let key=stack.last {
            if let cities=index.children[key] {return [key]+cities}
            return [key]+(index.groups[key] ?? []).sorted{($0.load,$0.id)<($1.load,$1.id)}.map(\.id)
        }
        if section==1 {return e.favorites.filter{index.node($0) != nil}}
        if section==2 {return e.recents.filter{index.node($0) != nil}}
        if index.countries.isEmpty {return ["auto"]+Settings.servers}
        if !region.isEmpty {
            return index.countries.filter {Locale.Region(index.node($0)?.code ?? "").continent?.identifier == region}
        }
        let top=full ? [String]():Array(suggested.prefix(4))
        return top+index.countries.filter{!top.contains($0)}
    }
    private func priority(_ key:String,_ text:String)->Int {
        guard let n=index.node(key) else {return 3}
        let name=index.byID[key] != nil ? key:key.hasPrefix("city:") ? n.city:n.country
        if name.lowercased()==text.lowercased() || (key==n.countryKey && n.code==text.uppercased()) {return 0}
        return name.lowercased().hasPrefix(text.lowercased()) ? 1:2
    }
    private func select(_ id:String) {
        guard !e.busy else {return}
        if e.active && id != e.profile && id != e.server {pending=id;return}
        if !e.active {e.chooseLocation(id)}
        focused=false
        onSelect?()
    }
    private func star(_ id:String) {
        if e.favorites.contains(id) {e.favorites.removeAll{$0==id}}
        else {e.favorites.insert(id,at:0)}
    }
    private func row(_ key:String)->some View {
        let selected=key==e.profile
        let isParent=stack.last==key && term.isEmpty
        let favorite=e.favorites.contains(key)
        let n=index.node(key)
        let name=key=="auto" && !isParent ? (full || !term.isEmpty ? "United States":"Fastest US"):isParent ? "Fastest in "+(n?.countryKey==key ? n?.country ?? "United States":e.titleFor(key)):e.titleFor(key)
        return HStack(spacing:5) {
            Button {select(key)} label:{
                HStack(spacing:10) {
                    if isParent {Image(systemName:"bolt.fill").foregroundStyle(Color.blue).frame(width:26)}
                    else {Text(n?.flag ?? (key=="es145" ? "🇪🇸":"🇺🇸")).font(.system(size:21)).frame(width:30,height:30).background(Color.primary.opacity(0.06),in:Circle()).frame(width:26)}
                    VStack(alignment:.leading,spacing:2) {
                        Text(name).font(.system(size:13,weight:.semibold)).lineLimit(1)
                        Text(e.locationDetail(key)).font(.system(size:11)).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength:2)
                    if let n=index.byID[key] {
                    ProgressView(value:Double(n.load),total:100).progressViewStyle(.linear)
                        .tint(n.load<60 ? .mint:.orange).frame(width:38).help("Reported server load")
                }
                if let ms=e.times[key] {Text("\(ms) ms").font(.caption).foregroundStyle(.secondary)}
                    if selected {Image(systemName:"checkmark.circle.fill").foregroundStyle(Color.blue)}
                }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
            }.disabled(e.busy).help("Choose "+name)
            Button{star(key)} label:{
                Image(systemName:favorite ? "star.fill":"star").foregroundStyle(favorite ? Color.orange:Color.secondary).frame(width:23,height:30).contentShape(Rectangle())
            }.accessibilityLabel((favorite ? "Unfavorite ":"Favorite ")+name)
            if !isParent && index.groups[key] != nil {
                Button{query="";stack.append(key)} label:{
                    Image(systemName:"chevron.right").font(.system(size:11,weight:.semibold)).frame(width:23,height:30).contentShape(Rectangle())
                }.help(index.children[key] == nil ? "Browse servers":"Browse cities").accessibilityLabel("Browse "+name)
            } else {Color.clear.frame(width:23,height:1)}
        }.padding(.horizontal,9).frame(height:45)
        .background(selected ? Brand.blue.opacity(0.19):hover==key ? Color.primary.opacity(0.06):Color.clear,in:RoundedRectangle(cornerRadius:10))
        .onHover{hover=$0 ? key:nil}
    }
    var body:some View {
        Group {
            if full {
                GeometryReader { geo in
                    HStack(alignment:.top,spacing:14) {
                        Box { directory.frame(maxHeight:.infinity,alignment:.top) }
                        ScrollView {
                            VStack(spacing:12) {
                                VPNCard(e:e,compact:true,tall:true){e.page=2}
                                if e.busy || (!e.active && e.status.contains("—")) {
                                    Text(e.status).font(.callout).foregroundStyle(.secondary)
                                }
                                Box {
                                    HStack {
                                        Text("Quick picks").font(.headline)
                                        Spacer()
                                        Image(systemName:"bolt.fill").foregroundStyle(Brand.link)
                                    }
                                    QuickPlaces(e:e,choose:select)
                                }
                            }
                        }.frame(width:min(340,geo.size.width*0.434))
                    }
                }
            } else {directory}
        }.buttonStyle(.plain).task{await e.refresh()}
    }
    private var directory:some View {
        let keys=rows
        return VStack(alignment:.leading,spacing:9) {
            HStack {
                if let key=stack.last,term.isEmpty {
                    Button{stack.removeLast()}label:{Label(index.children[key] == nil ? e.titleFor(key):index.node(key)?.country ?? "Countries",systemImage:"chevron.left").font(.headline)}
                } else {
                    Text("Locations").font(full ? .title2.bold():.headline)
                    if e.loading {ProgressView().controlSize(.small)}
                }
                Spacer()
                if e.directoryError {Text("Offline").font(.caption).foregroundStyle(.secondary);Button("Retry"){Task{await e.refresh(force:true)}}.foregroundStyle(Brand.link)}
                else if !full && onSelect==nil {
                    Button{e.page=3}label:{HStack(spacing:4){Text("All locations");Image(systemName:"chevron.right").font(.caption2)}}.foregroundStyle(Brand.link)
                } else {Text("\(index.countries.count) countries · \(index.cities.count) cities").font(.caption).foregroundStyle(.secondary)}
            }

            SearchBar(prompt:"Country, city or server ID",text:$query)
                .focused($focused)
                .overlay(RoundedRectangle(cornerRadius:9).strokeBorder(Color.blue.opacity(focused ? 0.7:0)))
                .onSubmit {if !term.isEmpty, pending==nil, let first=keys.first {select(first)}}
                .background(Button("Find location"){focused=true}.keyboardShortcut("f",modifiers:.command).opacity(0).accessibilityHidden(true))
            if stack.isEmpty && term.isEmpty {
                HStack(spacing:16) {
                    ForEach(0..<3,id:\.self){i in
                        Button{section=i}label:{
                            Text(["All","Favorites","Recents"][i]).font(.system(size:12,weight:.semibold))
                                .foregroundStyle(section==i ? Color.primary:Color.secondary)
                                .padding(.bottom,5).overlay(alignment:.bottom){Capsule().fill(section==i ? Brand.link:Color.clear).frame(height:2)}
                        }
                    }
                    Spacer()
                    if section==0 {
                        Menu {
                            ForEach(["","150","019","142","002","009"],id:\.self){code in
                                Button {region=code} label:{
                                    if region==code {Label(regions[code]!,systemImage:"checkmark")}
                                    else {Text(regions[code]!)}
                                }
                            }
                        } label:{Label(regions[region]!,systemImage:"globe").font(.caption.weight(.medium))}
                        .menuStyle(.borderlessButton).fixedSize().help("Filter countries by region")
                    }
                }
            }
            if full && (!term.isEmpty || stack.last != nil) {
                Text(!term.isEmpty ? "Search results · "+String(keys.count):index.children[stack.last ?? ""] == nil ? "Servers by lowest load":"Cities").font(.caption).foregroundStyle(.secondary)
            }
            if let id=pending {
                VStack(alignment:.leading,spacing:10) {
                    Text("Switch to "+e.titleFor(id)+(index.byID[id] != nil ? " · "+id.uppercased():"")+"?").font(.headline)
                    Text("Traffic uses your regular connection while the new server is tested. If testing fails, the VPN stays off.").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    HStack{Button("Cancel"){pending=nil};Spacer();Button("Switch location"){pending=nil;onSelect?();Task{await e.reconnectTo(id)}}.buttonStyle(PrimaryAction())}
                }.padding(9).frame(maxWidth:.infinity).background(Brand.panel,in:RoundedRectangle(cornerRadius:12))
            } else {
                ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(spacing:2) {
                        if keys.isEmpty {
                            Text(!term.isEmpty ? "No matching locations":section==1 ? "Star a location to save it here.":"Your recent connections will appear here.").foregroundStyle(.secondary).padding(.vertical,25)
                        }
                        ForEach(keys,id:\.self){key in row(key)}
                    }
                }.onAppear {
                    if full && section==0 && stack.isEmpty && term.isEmpty && region.isEmpty,
                       let country=index.node(e.profile)?.countryKey {
                        reader.scrollTo(country,anchor:.center)
                    }
                }
                }.id("\(region)-\(section)-\(term)-\(stack.last ?? "")").frame(height:full ? nil:compact ? 139:186)
            }
        }
    }
}

struct QuickPlaces:View {
    @ObservedObject var e:Engine
    let choose:(String)->Void
    var body:some View {
        var seen=Set<String>()
        let keys=([e.profile,"auto"]+e.favorites+e.recents+["country:ES","country:GB","country:JP","country:CA"]).filter{e.destinations.node($0) != nil && seen.insert($0).inserted}
        return VStack(spacing:5){
            ForEach(keys.prefix(4),id:\.self){key in
                Button {choose(key)} label:{
                    HStack(spacing:10) {
                            Text(e.destinations.node(key)?.flag ?? "").font(.title2)
                            VStack(alignment:.leading,spacing:2) {
                                Text(e.titleFor(key)).lineLimit(1).font(.headline)
                                Text(e.locationDetail(key)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer()
                            if e.profile==key {Image(systemName:"checkmark.circle.fill").foregroundStyle(Brand.link)}
                            else if e.favorites.contains(key){Image(systemName:"star.fill").foregroundStyle(.orange)}
                            else if e.recents.contains(key){Image(systemName:"clock").foregroundStyle(.secondary)}
                    }.padding(.horizontal,10).padding(.vertical,6).frame(maxWidth:.infinity,alignment:.leading)
                    .background(e.profile==key ? Brand.blue.opacity(0.19):Brand.panel,in:RoundedRectangle(cornerRadius:13))
                    .overlay(RoundedRectangle(cornerRadius:13).strokeBorder(e.profile==key ? Brand.link.opacity(0.45):Brand.border))
                }.buttonStyle(.plain).disabled(e.busy)
            }
        }
    }
}
