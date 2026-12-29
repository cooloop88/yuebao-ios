import Foundation

// MARK: - JSON 取值辅助
extension Dictionary where Key == String, Value == Any {
    func s(_ k: String) -> String {
        guard let v = self[k] else { return "" }
        if let str = v as? String { return str }
        if let n = v as? NSNumber { return n.stringValue }
        return ""
    }
    func i(_ k: String) -> Int {
        guard let v = self[k] else { return 0 }
        if let n = v as? NSNumber { return n.intValue }
        if let str = v as? String { return Int(str) ?? Int(Double(str) ?? 0) }
        return 0
    }
    func d(_ k: String) -> Double {
        guard let v = self[k] else { return 0 }
        if let n = v as? NSNumber { return n.doubleValue }
        if let str = v as? String { return Double(str) ?? 0 }
        return 0
    }
    func b(_ k: String) -> Bool {
        guard let v = self[k] else { return false }
        if let n = v as? NSNumber { return n.boolValue }
        if let str = v as? String { return str == "true" || str == "1" }
        return false
    }
    func dict(_ k: String) -> [String: Any]? { return self[k] as? [String: Any] }
    func arr(_ k: String) -> [Any]? { return self[k] as? [Any] }
    func dictArr(_ k: String) -> [[String: Any]] { return (self[k] as? [Any] ?? []).compactMap { $0 as? [String: Any] } }
    func has(_ k: String) -> Bool { return self[k] != nil && !(self[k] is NSNull) }
}

func YBAbsURL(_ s: String) -> String {
    let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
    if t.isEmpty { return "" }
    if t.hasPrefix("http://") || t.hasPrefix("https://") { return t }
    if t.hasPrefix("//") { return "https:" + t }
    return "https://s201.lzjoy.com/" + t.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
}

// MARK: - 模型
struct OpernTab {
    let id: Int
    let name: String
    let img: String
}

struct OpernItem {
    var raw: [String: Any]
    init(raw: [String: Any]) { self.raw = raw }

    var learningId: String { raw.s("learning_id") }
    var name: String { raw.s("learning_name") }
    var nameEn: String { raw.s("learning_name_en") }
    var tonality: String { raw.s("tonality") }
    var tonalityKey: String { raw.s("tonality_key") }
    var opernType: String { raw.s("opern_type") }
    var opernTypeDesc: String { raw.s("opern_type_desc") }
    var composer: String { raw.s("composer").isEmpty ? raw.s("category_name") : raw.s("composer") }
    var uploadUserName: String { raw.s("upload_user_name") }
    var parentCategoryName: String { raw.s("parent_category_name") }
    var categoryName: String { raw.s("category_name") }
    var difficultyGrade: String { raw.s("difficulty_grade") }
    var instrumentDesc: String { raw.s("instrument_desc") }
    var imageUrl: String { YBAbsURL(raw.s("image_address")) }
    var playUrl: String { YBAbsURL(raw.s("play_json")) }
    var accUrl: String { YBAbsURL(raw.s("accompaniment_url")) }
    var singUrl: String { YBAbsURL(raw.s("sing_ccmz")) }
    var auditionUrl: String { YBAbsURL(raw.s("audition_urtext")) }
    var singState: String { raw.s("sing_state") }
    var hitNum: String { raw.s("hit_num") }
    var firstCategoryId: Int { raw.i("first_category_id") }
    var secondCategoryId: Int { raw.i("second_category_id") }
    var desc: String { raw.s("opern_desc") }
    var tags: String { raw.s("tags") }
    var keywords: String { raw.s("keywords") }
    var hasAcc: Bool { !accUrl.isEmpty }
    var hasSing: Bool { !singUrl.isEmpty }
    /// 本地搜索匹配
    func matches(_ kw: String) -> Bool {
        let k = kw.lowercased()
        let hay = [name, nameEn, composer, tonality, opernTypeDesc, categoryName, parentCategoryName, tags, keywords, instrumentDesc, desc].joined(separator: " ").lowercased()
        return hay.contains(k)
    }
}

struct HomeConfig {
    var noteColors: [String] = ["#111111", "#825308", "#007A84", "#FFFFFF"]
    var cursorColors: [String] = ["#AAD094", "#EBB92D", "#A22D2A", "#AC3D14", "#DC0101"]
    var defaultNoteColor = "#111111"
    var defaultCursorColor = "#AAD094"
    var defaultBgImage = ""
    var bgColor = "#FFFFFF"
    var jianpuSize: Double = 1.6
    var findTitle = "体验曲目"
    var kfImg = ""
    var desc = ""
}

struct OpernListPage {
    var items: [OpernItem]
    var totalCount: Int
    var totalPages: Int
}

final class ApiClient {
    static let shared = ApiClient()
    static let base = "https://yue.lzjoy.com"
    let session: URLSession

    init() {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 20
        cfg.timeoutIntervalForResource = 60
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        self.session = URLSession(configuration: cfg)
    }

    private func request(path: String, params: [String: Any]?, get: Bool, completion: @escaping (Result<[String: Any], Error>) -> Void) {
        let baseURL = ApiClient.base + path
        var req: URLRequest
        if get {
            let q = params?.map { "\($0.key)=\($0.value)" }.joined(separator: "&") ?? ""
            let url = q.isEmpty ? baseURL : baseURL + "?" + q
            req = URLRequest(url: URL(string: url) ?? URL(string: baseURL)!)
            req.httpMethod = "GET"
        } else {
            req = URLRequest(url: URL(string: baseURL)!)
            req.httpMethod = "POST"
            req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            let body = (params ?? [:]).map { "\(ApiClient.esc("\($0.key)"))=\(ApiClient.esc("\($0.value)"))" }.joined(separator: "&")
            req.httpBody = body.data(using: .utf8)
        }
        req.setValue("okhttp/3.12.0", forHTTPHeaderField: "User-Agent")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        session.dataTask(with: req) { data, _, err in
            DispatchQueue.main.async {
                if let e = err { completion(.failure(e)); return }
                guard let d = data, let obj = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else {
                    completion(.failure(NSError(domain: "YBApi", code: -1, userInfo: [NSLocalizedDescriptionKey: "网络返回格式错误"])))
                    return
                }
                let code = obj.s("returnCode")
                if !code.isEmpty && code != "0000" && code != "0" {
                    completion(.failure(NSError(domain: "YBApi", code: -2, userInfo: [NSLocalizedDescriptionKey: obj.s("returnMsg")])))
                    return
                }
                completion(.success(obj))
            }
        }.resume()
    }

    private static func esc(_ s: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s
    }

    // MARK: 接口
    func fetchTabs(completion: @escaping ([OpernTab]) -> Void) {
        request(path: "/home/index/getOpernTab", params: nil, get: true) { result in
            guard case .success(let obj) = result, let datas = obj.dict("datas"), let list = datas.arr("list") else { completion([]); return }
            let tabs = list.compactMap { $0 as? [String: Any] }.map { OpernTab(id: $0.i("id"), name: $0.s("name"), img: YBAbsURL($0.s("img"))) }
            completion(tabs)
        }
    }

    func fetchOpernList(tabId: Int, page: Int, size: Int = 10, completion: @escaping (Result<OpernListPage, Error>) -> Void) {
        let params: [String: Any] = ["page": page, "size": size, "tab_id": tabId]
        request(path: "/home/index/getOpernList", params: params, get: false) { result in
            switch result {
            case .failure(let e): completion(.failure(e))
            case .success(let obj):
                let datas = obj.dict("datas") ?? obj.dict("data") ?? [:]
                let list = datas.dictArr("list").map { OpernItem(raw: $0) }
                let total = datas.i("total_count")
                var pages = datas.i("total_pages")
                if pages <= 0 { pages = total > 0 ? Int(ceil(Double(total) / Double(max(size, 1)))) : 1 }
                completion(.success(OpernListPage(items: list, totalCount: total, totalPages: pages)))
            }
        }
    }

    /// 按 learning_id 检索曲谱：公开列表接口没有详情参数，改为遍历各分类第 1 页并在本地索引中查找。
    func findOpern(learningId: String, completion: @escaping (OpernItem?) -> Void) {
        if let cached = LibraryStore.shared.cachedOpern(learningId) { completion(cached); return }
        DispatchQueue.global(qos: .userInitiated).async {
            var tabs = LibraryStore.shared.cachedTabs.map { $0.id }
            if tabs.isEmpty { tabs = [1, 2, 3, 4, 6] }
            let group = DispatchGroup()
            let lock = NSLock()
            var found: OpernItem?
            for t in tabs {
                group.enter()
                self.fetchOpernList(tabId: t, page: 1, size: 50) { res in
                    if case .success(let p) = res, let hit = p.items.first(where: { $0.learningId == learningId }) {
                        lock.lock(); if found == nil { found = hit }; lock.unlock()
                        LibraryStore.shared.cacheOpern(hit)
                    }
                    group.leave()
                }
            }
            group.notify(queue: .main) {
                if let f = found { completion(f) }
                else if let c = LibraryStore.shared.cachedOpern(learningId) { completion(c) }
                else { completion(nil) }
            }
        }
    }

    func fetchHomeConfig(completion: @escaping (HomeConfig) -> Void) {
        request(path: "/home/user/HomeConfig", params: [:], get: false) { result in
            var cfg = HomeConfig()
            if case .success(let obj) = result, let d = obj.dict("datas") {
                if let arr = d.arr("note_color_arr") { cfg.noteColors = arr.compactMap { $0 as? String } }
                if let arr = d.arr("cursor_color_arr") { cfg.cursorColors = arr.compactMap { $0 as? String } }
                if let def = d.dict("default_arr") {
                    if !def.s("note_color").isEmpty { cfg.defaultNoteColor = def.s("note_color") }
                    if !def.s("cursor_color").isEmpty { cfg.defaultCursorColor = def.s("cursor_color") }
                    cfg.defaultBgImage = YBAbsURL(def.s("bg_img"))
                }
                if d.d("jianpu_size") > 0 { cfg.jianpuSize = d.d("jianpu_size") }
                if !d.s("opern_find_title").isEmpty { cfg.findTitle = d.s("opern_find_title") }
                cfg.kfImg = YBAbsURL(d.s("kf_img"))
            }
            LibraryStore.shared.homeConfig = cfg
            completion(cfg)
        }
    }

    struct CoursePage {
        var desc: String = ""
        var images: [[String: Any]] = []
        var list: [[String: Any]] = []
    }

    func fetchCourseList(page: Int = 1, size: Int = 20, completion: @escaping (CoursePage) -> Void) {
        request(path: "/home/index/getCourseList", params: ["page": page, "size": size], get: false) { result in
            var p = CoursePage()
            if case .success(let obj) = result, let d = obj.dict("datas") {
                p.desc = d.s("desc")
                p.images = d.dictArr("img_list")
                p.list = d.dictArr("list")
            }
            completion(p)
        }
    }
}
