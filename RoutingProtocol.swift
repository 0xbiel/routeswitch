import Foundation
import Security

enum RoutingService {
    static let name="local.biel.RouteSwitchFree.router"
    static let plist=name+".plist"
    // The app and helper must come from the same Apple signing team.
    private static let teamID:String = {
        var code:SecCode?
        var executable:SecStaticCode?
        var info:CFDictionary?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code,
              SecCodeCopyStaticCode(code, [], &executable) == errSecSuccess, let executable,
              SecCodeCopySigningInformation(executable, SecCSFlags(rawValue:kSecCSSigningInformation), &info) == errSecSuccess,
              let team=(info as? [String:Any])?[kSecCodeInfoTeamIdentifier as String] as? String,
              team.range(of:"^[A-Z0-9]{10}$",options:.regularExpression) != nil else {
            fatalError("A team-signed build is required for routing.")
        }
        return team
    }()
    static func requirement(_ id:String)->String {
        "anchor apple generic and identifier \"\(id)\" and certificate leaf[subject.OU] = \"\(teamID)\""
    }
}

@objc(RouteSwitchRouting) protocol RouteControl {
    func begin(_ request:Data, reply:@escaping (Bool)->Void)
    func change(_ all:Bool, reply:@escaping (Bool)->Void)
    func running(_ reply:@escaping (Bool)->Void)
}

struct RoutingRequest:Codable {
    let paths:[String]
    let all:Bool
    let port:Int
    let token:String
    let endpoint:String
    func configuration(_ mode:Bool) throws -> Data {
        guard (50000...59999).contains(port),UUID(uuidString:token) != nil,
              paths.count<=512,mode || !paths.isEmpty,
              paths.allSatisfy({$0.utf8.count<1024 && ($0 as NSString).standardizingPath==$0}),
              !endpoint.utf8.contains(0),endpoint.count<=15 else { throw CocoaError(.fileReadCorruptFile) }
        var ip=in_addr()
        guard inet_pton(AF_INET,endpoint,&ip)==1 else {throw CocoaError(.fileReadCorruptFile)}
        let first=ip.s_addr & 255
        guard first != 0,first != 127, first<224 else {throw CocoaError(.fileReadCorruptFile)}
        return try Settings.routing(paths:paths,all:mode,port:port,token:token,endpoint:endpoint)
    }
}
