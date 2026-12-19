import Foundation
@main struct RequestChecks {
    static func main() throws {
        func data(_ port:Int=52000,_ token:String=UUID().uuidString,_ ip:String="192.0.2.4",_ paths:[String]=Settings.defaults) throws -> Data {
            let input=RoutingRequest(paths:paths,all:false,port:port,token:token,endpoint:ip)
            let request=try JSONDecoder().decode(RoutingRequest.self,from:JSONEncoder().encode(input))
            return try request.configuration(false)
        }
        let obj=try JSONSerialization.jsonObject(with:data()) as! [String:Any]
        let proxy=(obj["proxies"] as! [[String:Any]])[0]
        precondition(proxy["server"] as? String=="127.0.0.1")
        precondition((obj["rules"] as? [String])?.last=="MATCH,DIRECT")
        precondition((try? data(80))==nil)
        precondition((try? data(52000,"bad"))==nil)
        precondition((try? data(52000,UUID().uuidString,"127.0.0.1"))==nil)
        precondition((try? data(52000,UUID().uuidString,"192.0.2.4",[]))==nil)
        precondition((try? data(52000,UUID().uuidString,"192.0.2.4",["/a,b.app"]))==nil)
        print("Routing request checks passed")
    }
}
