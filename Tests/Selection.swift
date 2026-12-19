import Foundation
@main struct SelectionTest {
    static func main() async throws {
        let auto=Selection.plans(auto:true,tcp:false,index:-1)
        precondition(auto.map{Settings.port($0.0,$0.1)} == [1231,1231,1194,443])
        precondition(auto.map{$0.0} == [false,true,false,true])
        precondition(Selection.plans(auto:true,tcp:true,index:-1).allSatisfy{$0.0})
        precondition(Selection.plans(auto:true,tcp:false,index:2).allSatisfy{$0.1==2})
        precondition(Selection.plans(auto:false,tcp:false,index:-1).count==1)
        let start=Date()
        let results=try await Selection.race(["us1","us2","us3"]) { id,_ in
            try await Task.sleep(nanoseconds:id=="us1" ? 5_000_000_000 : id=="us2" ? 100_000_000:200_000_000)
            return Trial(id:id,text:nil,result:.init(ms:id=="us2" ? 250:150,message:"HTTPS passed"))
        }
        let elapsed=Date().timeIntervalSince(start)
        let samples=Dictionary(uniqueKeysWithValues:results.map{($0.id,$0.result.ms!)})
        precondition(Probe.winner(samples)=="us3" && results.count==2 && elapsed<2)
        print("Simulated slow server, seconds:",elapsed)
        let failures=try await Selection.race(["us1","us2","us3"]) { id,_ in
            Trial(id:id,text:nil,result:.init(ms:nil,message:"Timeout"))
        }
        precondition(failures.count==3 && failures.allSatisfy{$0.result.ms==nil})
        let fatal=try await Selection.race(["us1","us2"]) { id,_ in
            if id=="us2" {try await Task.sleep(nanoseconds:5_000_000_000)}
            return Trial(id:id,text:nil,result:.init(ms:nil,message:"Certificate check failed"))
        }
        precondition(fatal.count==1 && fatal.first!.fatal)
        print("Failure handling passed")
    }
}
