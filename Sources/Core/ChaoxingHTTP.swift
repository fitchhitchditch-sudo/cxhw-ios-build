import Foundation

enum ChaoxingHTTP {
    static let uaPC = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/129.0.0.0 Safari/537.36 Edg/129.0.0.0"
    private static let volatileCookies: Set<String> = ["route", "k8s", "k8sexam", "jrose"]

    struct Resp {
        var code: Int = 0
        var body: String = ""
        var url: String = ""
        var error: String?

        var isOk: Bool {
            error == nil && code >= 200 && code < 400 && !body.isEmpty
        }

        var brief: String {
            if let error { return "ERR \(error)" }
            return "HTTP \(code) len=\(body.count)"
        }
    }

    static func cleanCookie(_ jar: String) -> String {
        guard !jar.isEmpty else { return "" }
        var kept: [String] = []
        for part in jar.split(separator: ";") {
            let kv = part.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let eq = kv.firstIndex(of: "=") else { continue }
            let k = kv[..<eq].trimmingCharacters(in: .whitespacesAndNewlines)
            if volatileCookies.contains(k.lowercased()) { continue }
            let v = kv[kv.index(after: eq)...].trimmingCharacters(in: .whitespacesAndNewlines)
            kept.append("\(k)=\(v)")
        }
        return kept.joined(separator: "; ")
    }

    static func get(_ url: String, cookie: String, referer: String) async -> Resp {
        await request(method: "GET", urlStr: url, cookie: cookie, referer: referer, form: nil, ajax: false)
    }

    static func getPc(_ url: String, cookie: String, referer: String) async -> Resp {
        await request(method: "GET", urlStr: url, cookie: cookie, referer: referer, form: nil, ajax: false)
    }

    static func postFormPc(_ url: String, cookie: String, referer: String, form: String) async -> Resp {
        await request(method: "POST", urlStr: url, cookie: cookie, referer: referer, form: form, ajax: false)
    }

    static func postJson(_ urlStr: String, bearer: String, json: String) async -> Resp {
        guard let url = URL(string: urlStr) else {
            return Resp(error: "Bad URL")
        }
        var req = URLRequest(url: url, timeoutInterval: 120)
        req.httpMethod = "POST"
        req.setValue("cxhw/2.15", forHTTPHeaderField: "User-Agent")
        req.setValue("application/json; charset=UTF-8", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if !bearer.isEmpty {
            req.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization")
        }
        req.httpBody = json.data(using: .utf8)

        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            let http = resp as? HTTPURLResponse
            let code = http?.statusCode ?? 0
            let body = decodeBody(data, contentType: http?.value(forHTTPHeaderField: "Content-Type"))
            return Resp(code: code, body: body, url: urlStr, error: nil)
        } catch {
            return Resp(url: urlStr, error: error.localizedDescription)
        }
    }

    private final class AntispiderRedirectBlocker: NSObject, URLSessionTaskDelegate {
        var blockedAntispiderURL: String?

        func urlSession(
            _ session: URLSession,
            task: URLSessionTask,
            willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest,
            completionHandler: @escaping (URLRequest?) -> Void
        ) {
            let target = request.url?.absoluteString ?? ""
            if target.lowercased().contains("antispider") {
                blockedAntispiderURL = target
                completionHandler(nil)
                return
            }
            completionHandler(request)
        }
    }

    private static func request(
        method: String,
        urlStr: String,
        cookie: String,
        referer: String,
        form: String?,
        ajax: Bool
    ) async -> Resp {
        guard let url = URL(string: urlStr) else {
            return Resp(url: urlStr, error: "Bad URL")
        }
        var req = URLRequest(url: url, timeoutInterval: 25)
        req.httpMethod = method
        req.httpShouldHandleCookies = false
        req.setValue(uaPC, forHTTPHeaderField: "User-Agent")
        req.setValue(
            ajax
                ? "application/json, text/javascript, */*; q=0.01"
                : "text/html,application/xhtml+xml,application/xml;q=0.9,image/webp,*/*;q=0.8",
            forHTTPHeaderField: "Accept"
        )
        req.setValue("zh-CN,zh;q=0.9", forHTTPHeaderField: "Accept-Language")
        if ajax {
            req.setValue("XMLHttpRequest", forHTTPHeaderField: "X-Requested-With")
        }
        if cookie.count > 1 {
            req.setValue(cookie, forHTTPHeaderField: "Cookie")
        }
        if !referer.isEmpty {
            req.setValue(referer, forHTTPHeaderField: "Referer")
        }
        if method == "POST" {
            if let host = url.host {
                req.setValue("https://\(host)", forHTTPHeaderField: "Origin")
            }
            req.setValue("application/x-www-form-urlencoded; charset=UTF-8", forHTTPHeaderField: "Content-Type")
            req.httpBody = (form ?? "").data(using: .utf8)
        }

        let blocker = AntispiderRedirectBlocker()
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieAcceptPolicy = .never
        config.timeoutIntervalForRequest = 25
        let session = URLSession(configuration: config, delegate: blocker, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }

        do {
            let (data, resp) = try await session.data(for: req)
            let http = resp as? HTTPURLResponse
            let code = http?.statusCode ?? 0
            if let blockedURL = blocker.blockedAntispiderURL {
                return Resp(code: code, body: "", url: blockedURL, error: nil)
            }
            let finalURL = http?.url?.absoluteString ?? urlStr
            let body = decodeBody(data, contentType: http?.value(forHTTPHeaderField: "Content-Type"))
            return Resp(code: code, body: body, url: finalURL, error: nil)
        } catch {
            return Resp(url: urlStr, error: error.localizedDescription)
        }
    }

    private static func decodeBody(_ data: Data, contentType: String?) -> String {
        let lowerCT = (contentType ?? "").lowercased()
        let gbkEnc = String.Encoding(
            rawValue: CFStringConvertEncodingToNSStringEncoding(
                CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)
            )
        )
        if lowerCT.contains("gbk") || lowerCT.contains("gb2312") {
            if let s = String(data: data, encoding: gbkEnc) { return s }
        }
        if let s = String(data: data, encoding: .utf8) {
            if !lowerCT.contains("charset") {
                let replacementCount = s.reduce(0) { $0 + ($1 == "\u{FFFD}" ? 1 : 0) }
                if replacementCount > 3, let gbk = String(data: data, encoding: gbkEnc) {
                    return gbk
                }
            }
            return s
        }
        if let gbk = String(data: data, encoding: gbkEnc) {
            return gbk
        }
        return String(decoding: data, as: UTF8.self)
    }
}
