import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import NutriKit

private actor Refusals {
    var seen: [String] = []
    func add(_ e: APIError, _ token: String) { seen.append("\(e.code.rawValue) \(token)") }
}
private struct LockedKeychain: TokenStore {
    struct Locked: Error {}
    func token() async throws -> String? { throw Locked() }
    func setToken(_ token: String?) async throws { throw Locked() }
}

@Test func aRefusedSignInIsNotRepeated() async throws {
    let t = ScriptedTransport([answer(409, #"{"error":"account_exists","message":"Sign in the way you did before."}"#), answer()])
    let c = try #require(AppleCredential(identityToken: Data("a.b.c".utf8), nonce: AppleNonce(), authorizationCode: nil))
    do { _ = try await client(t).signInWithApple(c); Issue.record("must be refused") } catch let e as APIError { #expect(e.code == .accountExists && !e.isConnection) }
    #expect(await t.requests.count == 1)
}

@Suite struct APITests {
    @Test func headersAndAddress() async throws {
        let t = ScriptedTransport([answer(200, #"{"foods":[]}"#)])
        _ = try await client(t).searchFoods("пиво & 5%+/")
        let r = try #require(await t.requests.first)
        #expect(r.url.absoluteString == "https://nutri.example/api/v1/foods/search?q=%D0%BF%D0%B8%D0%B2%D0%BE%20%26%205%25%2B%2F")
        #expect(r.headers["Authorization"] == "Bearer ntr_st_test")
        #expect(r.headers["User-Agent"] == "nutri-ios/1.0.0 (build 12; iOS 18.1)")
    }
    @Test func productsOfTheShopsOnlyWhenAsked() async throws {
        let t = ScriptedTransport([answer(200, #"{"foods":[]}"#), answer(200, #"{"foods":[]}"#)])
        _ = try await client(t).searchFoods("dvaro kefyras")
        _ = try await client(t).searchFoods("dvaro kefyras", shops: true)
        let search = "https://nutri.example/api/v1/foods/search?q=dvaro%20kefyras"
        #expect(await t.requests.map(\.url.absoluteString) == [search, search + "&off=1"])
    }
    @Test func userAgentHoldsNothingPersonal() {
        #expect(AppInfo(version: "1.0", build: "1", system: "iPhone Анны\r\nX: 1").userAgent == "nutri-ios/1.0 (build 1; iPhone X 1)")
    }

    @Test func readingIsRepeatedWritingIsNot() async throws {
        let t = ScriptedTransport([fails(.networkConnectionLost), answer(503, "<html>"), answer(200, #"{"foods":[]}"#)])
        _ = try await client(t).recentFoods()
        #expect(await t.requests.count == 3)

        let w = ScriptedTransport([fails(.timedOut), answer()])
        await #expect(throws: APIError(code: .noAnswer, message: "URLError -1001")) { try await client(w).deleteFood(id: "x") }
        #expect(await w.requests.count == 1)

        let off = ScriptedTransport([fails(.notConnectedToInternet), answer()])
        await #expect(throws: APIError(code: .offline)) { _ = try await client(off).recentFoods() }
        #expect(await off.requests.count == 1, "no network: say so at once")
    }

    @Test func serverCodes() async throws {
        let t = ScriptedTransport([answer(409, #"{"error":"id_taken","message":"This id is taken"}"#), answer(418, #"{"error":"brand_new_code"}"#),
                                   answer(401, "<html>hotel</html>"), answer(200, "<html>hotel</html>")])
        let api = client(t)
        func code(_ work: () async throws -> Void) async -> APIError.Code? {
            do { try await work(); return nil } catch { return (error as? APIError)?.code }
        }
        #expect(await code { _ = try await api.createFood(FoodDraft(name: "x")) } == .idTaken)
        #expect(await code { try await api.deleteFood(id: "x") } == APIError.Code(rawValue: "brand_new_code"))
        #expect(await code { try await api.deleteFood(id: "x") } == .badResponse, "a foreign 401 does not end the session")
        #expect(await code { _ = try await api.me() } == .badResponse)
    }

    @Test func refusalsReachTheSession() async throws {
        let seen = Refusals()
        let t = ScriptedTransport([answer(401, #"{"error":"unauthorized"}"#), answer(403, #"{"error":"consent_required"}"#), answer(403, #"{"error":"bad_credentials"}"#)])
        let api = client(t, onRefusal: { await seen.add($0, $1) })
        for _ in 0..<3 { _ = try? await api.changePassword(current: "a", new: "b") }
        #expect(await seen.seen == ["unauthorized ntr_st_test", "consent_required ntr_st_test"])
    }

    @Test func noTokenAndLockedKeychain() async throws {
        let t = ScriptedTransport([])
        await #expect(throws: APIError(status: 401, code: .unauthorized, message: "Not signed in")) { _ = try await client(t, tokens: MemoryTokenStore()).me() }
        do { _ = try await client(t, tokens: LockedKeychain()).me(); Issue.record("must throw") } catch { #expect((error as? APIError)?.code == .tokenUnavailable) }
        #expect(await t.requests.isEmpty)
    }

    @Test func cancellationIsNotAnError() async {
        let t = ScriptedTransport([fails(.cancelled)])
        await #expect(throws: CancellationError.self) { _ = try await client(t).recentFoods() }
    }

    @Test func multipartPhoto() async throws {
        let t = ScriptedTransport([answer(200, #"{"photo_id":"bbbbbbbb-0000-4000-8000-000000000001"}"#)])
        let jpeg = Data([0xFF, 0xD8, 0x0D, 0x0A, 0xFF])
        #expect(try await client(t).uploadPhoto(jpeg) == "bbbbbbbb-0000-4000-8000-000000000001")
        let r = try #require(await t.requests.first), body = try #require(r.body)
        let type = try #require(r.headers["Content-Type"]), boundary = String(type.dropFirst("multipart/form-data; boundary=".count))
        #expect(body.range(of: jpeg) != nil)
        #expect(String(decoding: body, as: UTF8.self).contains("--\(boundary)\r\nContent-Disposition: form-data; name=\"image\"; filename=\"photo.jpg\"\r\nContent-Type: image/jpeg\r\n\r\n"))
        #expect(body.suffix(boundary.utf8.count + 8) == Data("\r\n--\(boundary)--\r\n".utf8))
    }

    @Test func entryBodies() throws {
        func item(_ e: NewEntry) throws -> [String: JSONValue] {
            guard case .object(let o) = e.body, case .array(let a)? = o["items"], case .object(let i)? = a.first else { throw CancellationError() }
            return i
        }
        let food = try item(.food(quark, grams: 150, date: day("2026-12-10"), meal: .lunch, id: "e1"))
        #expect(food == ["id": .string("e1"), "food_id": .string(quark.id), "grams": .number(150)])
        let quick = try item(.quick(name: " Обед ", kcal: 600, date: day("2026-12-10"), meal: .lunch, id: "e2"))
        #expect(quick["protein_g"] == .null && quick["grams"] == nil && quick["name"] == .string("Обед") && quick["estimated"] == .bool(false))
        let change = EntryChange(grams: 80, protein: .clear, note: .set("ок"))
        #expect(change.body == .object(["grams": .number(80), "protein_g": .null, "note": .string("ок")]))
        #expect(FoodDraft(name: "Сыр", per100: Nutrients(kcal: 350)).body(id: "f1").self == .object([
            "id": .string("f1"), "name": .string("Сыр"), "brand": .null, "barcode": .null, "basis": .string("g"), "estimated": .bool(false), "portions": .array([]),
            "kcal": .number(350), "protein_g": .null, "fat_g": .null, "sat_fat_g": .null, "carbs_g": .null, "sugars_g": .null, "fiber_g": .null, "salt_g": .null]))
    }
}

@Suite struct SignInTests {
    @Test func digests() {
        // RFC 7636, appendix B, and the empty string and "abc" of FIPS 180-4.
        #expect(PKCE(verifier: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk").challenge == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
        #expect(AppleNonce(raw: "abc").hashed == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        #expect(SHA256Digest.hex("") == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
        #expect(SHA256Digest.hex(String(repeating: "a", count: 119)).count == 64)
        #expect(PKCE().verifier != PKCE().verifier && PKCE().verifier.count >= 43)
    }

    @Test func callbacks() throws {
        func parse(_ s: String) -> AuthCallback? { AuthCallback(URL(string: s)!) }
        #expect(parse("nutri://auth?login=abc") == .code("abc"))
        #expect(parse("NUTRI://AUTH?login=abc") == .code("abc"))
        #expect(parse("nutri://auth?login_error=not_invited") == .refused(.notInvited))
        #expect(parse("nutri://auth?login_error=account_exists") == .refused(.accountExists))
        #expect(parse("nutri://auth") == .cancelled)
        #expect(parse("https://auth?login=abc") == nil && parse("nutri://open?login=abc") == nil)
    }

    @Test func links() {
        let id = "dddddddd-0000-4000-8000-000000000001"
        #expect(AppLink(URL(string: "https://nutri.example/recipes/\(id.uppercased())")!, host: "nutri.example") == .recipe(id: id))
        #expect(AppLink(URL(string: "https://nutri.example/welcome?token=t1")!, host: "nutri.example") == .welcome(token: "t1"))
        #expect(AppLink(URL(string: "https://evil.example/welcome?token=t1")!, host: "nutri.example") == nil)
    }

    @Test func googleRoundTrip() async throws {
        let t = ScriptedTransport([answer(200, #"{"token":"ntr_st_new"}"#), { _ in HTTPResponse(status: 200, body: try fixture("me")) }])
        let tokens = MemoryTokenStore()
        let s = NutriSession(configuration: client(t).configuration, transport: t, tokens: tokens, storage: try LocalStorage(root: temporaryFolder()))
        let page = URLComponents(url: await s.beginGoogleSignIn(), resolvingAgainstBaseURL: false)!
        #expect(page.path == "/api/v1/auth/google/start" && page.queryItems?.first == URLQueryItem(name: "app", value: "ios"))
        let state = try await s.finishGoogleSignIn(callback: URL(string: "nutri://auth?login=c1")!)
        #expect(state.me?.user.email == "anna@nutri.example")
        let sent = try json(await t.requests.first)
        #expect(Base64URL.encode(SHA256Digest.hash(sent["verifier"] as! String)) == page.queryItems?.last?.value)
        #expect(await tokens.token() == "ntr_st_new")
        // The same answer cannot be used twice.
        await #expect(throws: APIError.self) { try await s.finishGoogleSignIn(callback: URL(string: "nutri://auth?login=c1")!) }
        _ = await s.beginGoogleSignIn()
        do { _ = try await s.finishGoogleSignIn(callback: URL(string: "nutri://auth?login_error=full")!) } catch { #expect((error as? APIError)?.code == .full) }
    }

    @Test func googleIsLinkedOnlyWithOurOwnVerifier() async throws {
        let t = ScriptedTransport([answer(200, #"{"user":{"google_linked":true}}"#), answer(200, #"{"user":{"google_linked":false}}"#)])
        let s = NutriSession(configuration: client(t).configuration, transport: t, tokens: MemoryTokenStore("ntr_st_1"),
                             storage: try LocalStorage(root: temporaryFolder()))
        func code(_ link: String) async -> APIError.Code? {
            do { try await s.finishGoogleLink(callback: URL(string: link)!); return nil } catch { return (error as? APIError)?.code }
        }
        // Another app opens our address: nobody has asked for it.
        #expect(await code("nutri://auth?google_link=foreign") == .expired)
        // The code of one purpose is nothing for the other.
        _ = await s.beginGoogleSignIn()
        #expect(try await s.finishGoogleSignIn(callback: URL(string: "nutri://auth?google_link=foreign")!) == .signedOut)
        _ = await s.beginGoogleLink()
        #expect(try await s.finishGoogleLink(callback: URL(string: "nutri://auth?login=c1")!) == false)
        #expect(await t.requests.isEmpty, "nothing was sent")

        let page = URLComponents(url: await s.beginGoogleLink(), resolvingAgainstBaseURL: false)!
        func asked(_ name: String) -> String? { page.queryItems?.first { $0.name == name }?.value }
        #expect(page.path == "/api/v1/auth/google/start" && asked("link") == "1" && asked("app") == "ios" && asked("next") == "/profile")
        #expect(try await s.finishGoogleLink(callback: URL(string: "nutri://auth?google_link=c2&next=%2Fprofile")!))
        let request = try #require(await t.requests.first), sent = try json(request)
        #expect(request.method == "POST" && request.url.path == "/api/v1/me/google" && sent["code"] as? String == "c2")
        #expect(Base64URL.encode(SHA256Digest.hash(sent["verifier"] as! String)) == asked("challenge"))
        #expect(await code("nutri://auth?google_link=c2") == .expired, "once")

        _ = await s.beginGoogleLink()
        #expect(await code("nutri://auth?link_error=google_taken") == .googleTaken)
        _ = await s.beginGoogleLink()
        #expect(await code("nutri://auth") == nil, "cancelled")
        try await s.api.unlinkGoogle()
        #expect(await t.requests.map(\.method) == ["POST", "DELETE"])
    }

    @Test func googleCanBeLinkedSinceVersionSix() {
        func config(_ version: String, google: Bool = true) -> ServerConfig { ServerConfig(version: version, mcpURL: "", google: google) }
        #expect(!config("0.5.4").linksGoogle && !config("dev").linksGoogle && !config("0.6.0", google: false).linksGoogle)
        #expect(config("0.6.0").linksGoogle && config("0.6").linksGoogle && config("0.10.1").linksGoogle && config("1.0").linksGoogle)
    }
}
