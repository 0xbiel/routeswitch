import Foundation
@main struct WorldChecks {
    static func main() async throws {
        for tcp in [false,true] {
            let nodes=try await Catalog.world(tcp:tcp)
            let locations=Destinations(nodes)
            print(tcp ? "TCP":"UDP",nodes.count,locations.countries.count,locations.cities.count)
            precondition(locations.countries.count>50)
            precondition(locations.shortlist("auto").allSatisfy{$0.hasPrefix("us")})
            precondition(!Catalog.validID("us1/../fr1") && !Catalog.validID("es21\n"))
            for name in ["Barcelona","London","Tokyo","Toronto","Sydney","Sao Paulo","Paris"] {
                guard let first=nodes.first(where:{$0.city==name}) else {fatalError("Missing "+name)}
                let ids=locations.shortlist(first.cityKey)
                precondition(!ids.isEmpty && ids.allSatisfy{locations.byID[$0]?.city==name})
                precondition(locations.best(first.cityKey,[first.id:120,"us1":1])==first.id)
                let profile=try await Catalog.profile(first.id,tcp:tcp)
                let data=try Settings.make(first.id,user:"dummy",password:"dummy",all:false,port:50301,token:"dummy",tcp:tcp,index:0,downloaded:profile)
                precondition(!data.isEmpty)
                print(first.country,name,first.id,"OK")
            }
        }
    }
}
