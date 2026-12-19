import Foundation
@main struct VaultCheck {
    static func main() throws {
        #if write
        print("Writer build")
        #else
        print("Reader build")
        #endif
        guard CommandLine.arguments.count==3,let id=UUID(uuidString:CommandLine.arguments[1]) else {exit(1)}
        let vault=LoginVault(service:"local.biel.RouteSwitchFree.test."+id.uuidString)
        let dummy=ServiceLogin("sample","sample "+id.uuidString)
        if CommandLine.arguments[2]=="write" {
            try vault.save(ServiceLogin("sample","first"))
            try vault.save(dummy)
            print("Created and updated temporary item")
        } else {
            let item=try vault.read()
            try vault.forget()
            let deleted=try vault.read()
            precondition(item==dummy && deleted==nil)
            print("Second build read matching dummy item and verified deletion")
        }
    }
}
