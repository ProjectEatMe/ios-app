import Foundation
import Supabase

enum SupabaseConfig {
    static let projectURL = URL(string: "https://ekekeynrtsolzzunkgom.supabase.co")!
    static let anonKey = "sb_publishable_CN8znlPmAla7ERY-YbpdPg_UlupOwiZ"
}

let supabase = SupabaseClient(
    supabaseURL: SupabaseConfig.projectURL,
    supabaseKey: SupabaseConfig.anonKey,
    options: SupabaseClientOptions(
        auth: .init(emitLocalSessionAsInitialSession: true)
    )
)
