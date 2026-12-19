import Foundation
import Security

struct ServiceLogin: Codable, Equatable {
    let username:String
    let password:String
    init(_ user:String,_ pass:String) {
        username=user.trimmingCharacters(in:.whitespacesAndNewlines)
        password=pass.trimmingCharacters(in:.whitespacesAndNewlines)
    }
    var usable:Bool { !username.isEmpty && !password.isEmpty }
}

struct LoginVault {
    let service:String
    init(service:String = "local.biel.RouteSwitchFree.nordvpn.service") {self.service=service}
    private var query:[String:Any] {
        [kSecClass as String:kSecClassGenericPassword,
         kSecAttrService as String:service,
         kSecAttrAccount as String:"NordVPN manual connection"]
    }
    struct Problem:LocalizedError {
        let status:OSStatus
        var errorDescription:String? {
            "Keychain: "+(SecCopyErrorMessageString(status,nil) as String? ?? "Error \(status)")
        }
    }
    func read() throws -> ServiceLogin? {
        var request=query
        request[kSecReturnData as String]=true
        request[kSecMatchLimit as String]=kSecMatchLimitOne
        var item:CFTypeRef?
        let status=SecItemCopyMatching(request as CFDictionary,&item)
        if status==errSecItemNotFound {return nil}
        guard status==errSecSuccess else {throw Problem(status:status)}
        guard let data=item as? Data,let login=try? JSONDecoder().decode(ServiceLogin.self,from:data),login.usable else {throw Problem(status:errSecDecode)}
        return login
    }
    func save(_ login:ServiceLogin) throws {
        guard login.usable else {throw Problem(status:errSecParam)}
        let data=try JSONEncoder().encode(login)
        var record=query
        record[kSecAttrLabel as String]="RouteSwitch · NordVPN service credentials"
        record[kSecValueData as String]=data
        var status=SecItemAdd(record as CFDictionary,nil)
        if status==errSecDuplicateItem {
            status=SecItemUpdate(query as CFDictionary,[kSecValueData as String:data] as CFDictionary)
        }
        guard status==errSecSuccess else {throw Problem(status:status)}
    }
    func forget() throws {
        let status=SecItemDelete(query as CFDictionary)
        guard status==errSecSuccess || status==errSecItemNotFound else {throw Problem(status:status)}
    }
}
