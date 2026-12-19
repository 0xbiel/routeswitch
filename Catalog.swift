import Foundation
import Darwin

struct VPNNode: Hashable {
    let id:String
    let city:String
    let load:Int
    let rank:Int
    var code="US"
    var country="United States"
    var cityID=0
    var longitude=0.0
    var latitude=0.0
    var countryKey:String {code=="US" ? "auto":"country:"+code}
    var cityKey:String {"city:"+code+":"+String(cityID)}
    var score:Double { 0.6 * Double(rank) + 0.4 * Double(load) }
}

enum Catalog {
    enum Issue:LocalizedError {
        case noData, invalidProfile
        var errorDescription:String? {
            switch self {
            case .noData: return "Nord’s server directory is unavailable. Try again or select a manual server."
            case .invalidProfile: return "Nord’s OpenVPN profile was unavailable or incompatible."
            }
        }
    }
    static func fetch(_ url:String) async throws -> Data {
        guard let address=URL(string:url) else {throw Issue.noData}
        var request=URLRequest(url:address,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:15)
        request.httpShouldHandleCookies=false
        let (data,response)=try await URLSession.shared.data(for:request)
        guard (response as? HTTPURLResponse)?.statusCode==200, response.url?.host==address.host,
              response.url?.scheme=="https" else {throw Issue.noData}
        return data
    }
    static func live(tcp:Bool) async throws -> [VPNNode] {
        try await world(tcp:tcp).filter{$0.code=="US"}
    }
    static func world(tcp:Bool) async throws -> [VPNNode] {
        let tech=tcp ? "openvpn_tcp":"openvpn_udp"
        async let list=fetch("https://api.nordvpn.com/v1/servers?limit=25000")
        async let order=try? fetch("https://api.nordvpn.com/v1/servers/recommendations?filters%5Bcountry_id%5D=228&filters%5Bservers_technologies%5D%5Bidentifier%5D="+tech+"&limit=2500")
        return try await parseWorld(list,order,tcp:tcp)
    }
    static func parse(_ data:Data,_ order:Data?,tcp:Bool) throws -> [VPNNode] {
        try parseWorld(data,order,tcp:tcp).filter{$0.code=="US"}
    }
    static func validID(_ id:String)->Bool {
        id.range(of:#"^[a-z]{2}[0-9]{1,8}\z"#,options:.regularExpression) != nil
    }
    static func parseWorld(_ data:Data,_ order:Data?,tcp:Bool) throws -> [VPNNode] {
        typealias Row=[String:Any]
        guard let rows=try JSONSerialization.jsonObject(with:data) as? [Row] else {throw Issue.noData}
        var ranks=[String:Int]()
        if let order,let items=try? JSONSerialization.jsonObject(with:order) as? [Row] {
            for (i,item) in items.enumerated() {
                if let name=item["hostname"] as? String {ranks[name]=100*i/max(1,items.count)}
            }
        }
        let tech=tcp ? "openvpn_tcp":"openvpn_udp"
        var seen=Set<String>()
        let pool=rows.compactMap { row -> VPNNode? in
            guard row["status"] as? String=="online",
                  let host=row["hostname"] as? String,
                  let location=(row["locations"] as? [Row])?.first,
                  let country=location["country"] as? Row,
                  let code=country["code"] as? String,code.range(of:#"^[A-Z]{2}\z"#,options:.regularExpression) != nil,
                  let name=country["name"] as? String,
                  let place=country["city"] as? Row,let city=place["name"] as? String,
                  let cityID=place["id"] as? Int,
                  let lon=place["longitude"] as? Double ?? location["longitude"] as? Double,
                  let lat=place["latitude"] as? Double ?? location["latitude"] as? Double,
                  abs(lon)<=180,abs(lat)<=90,
                  host.hasSuffix(".nordvpn.com"),
                  host.hasPrefix(code=="GB" ? "uk":code.lowercased()),
                  validID(String(host.dropLast(".nordvpn.com".count))),
                  (row["groups"] as? [Row])?.contains(where:{$0["identifier"] as? String=="legacy_standard"})==true,
                  (row["technologies"] as? [Row])?.contains(where:{
                      $0["identifier"] as? String==tech && ($0["pivot"] as? Row)?["status"] as? String=="online"
                  })==true,seen.insert(host).inserted else {return nil}
            return VPNNode(id:String(host.prefix(while:{$0 != "."})),city:city,load:max(0,min(100,row["load"] as? Int ?? 100)),rank:ranks[host] ?? 50,code:code,country:name,cityID:cityID,longitude:lon,latitude:lat)
        }
        guard !pool.isEmpty else {throw Issue.noData}
        return pool.sorted { ($0.score,$0.id)<($1.score,$1.id) }
    }
    static func shortlist(_ pool:[VPNNode],count:Int=6)->[VPNNode] {
        var seen=Set<String>()
        let representatives=pool.filter{seen.insert($0.city).inserted}
        let chosen=Set(representatives)
        return Array((representatives+pool.filter{!chosen.contains($0)}).prefix(count))
    }
    static func profile(_ id:String,tcp:Bool) async throws -> String {
        guard validID(id) else {throw Issue.invalidProfile}
        let proto=tcp ? "tcp":"udp"
        let data=try await fetch("https://downloads.nordcdn.com/configs/files/ovpn_"+proto+"/servers/"+id+".nordvpn.com."+proto+".ovpn")
        guard data.count<65536,let text=String(data:data,encoding:.utf8) else { throw Issue.invalidProfile }
        return text
    }
}

// Share in-flight downloads between the dashboard, menu bar and connection test.
actor DirectoryCache {
    static let shared = DirectoryCache()
    private var entries = [Bool:(Date,[VPNNode])]()
    private var pending = [Bool:Task<[VPNNode],Error>]()
    func nodes(tcp:Bool) async throws -> [VPNNode] {
        if let (date,nodes)=entries[tcp], Date().timeIntervalSince(date)<120 {return nodes}
        if let task=pending[tcp] {return try await task.value}
        let task=Task {try await Catalog.world(tcp:tcp)}
        pending[tcp]=task
        defer {pending[tcp]=nil}
        let nodes=try await task.value
        entries[tcp]=(Date(),nodes)
        return nodes
    }
}

struct Destinations {
    let byID:[String:VPNNode]
    let groups:[String:[VPNNode]]
    let countries:[String]
    let cities:[String]
    let children:[String:[String]]
    init(_ nodes:[VPNNode]=[]) {
        byID=Dictionary(nodes.map{($0.id,$0)},uniquingKeysWith:{a,_ in a})
        let regions=Dictionary(grouping:nodes,by: \.countryKey)
        let towns=Dictionary(grouping:nodes,by: \.cityKey)
        groups=regions.merging(towns,uniquingKeysWith:{a,_ in a})
        countries=regions.keys.sorted{regions[$0]![0].country.localizedCaseInsensitiveCompare(regions[$1]![0].country) == .orderedAscending}
        cities=towns.keys.sorted{towns[$0]![0].city.localizedCaseInsensitiveCompare(towns[$1]![0].city) == .orderedAscending}
        children=Dictionary(grouping:cities){towns[$0]![0].countryKey}
    }
    func node(_ key:String)->VPNNode? {byID[key] ?? groups[key]?.first}
    func shortlist(_ key:String)->[String] {
        Catalog.shortlist(groups[key] ?? []).map(\.id)
    }
    func best(_ key:String,_ times:[String:Int])->String? {
        let ids=Set(shortlist(key))
        let available=times.filter{ids.contains($0.key) && $0.value>0}
        return available.min{($0.value,$0.key)<($1.value,$1.key)}?.key
    }
}
